package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

type reply struct {
	Error   bool
	Chapter string
	Today   bool
	Type    string
	Title   string
	Status  int
	Key     string
	Next    string
	Layers  int64
	Empty   bool
}

// Read actual Wavelet response bodies. Only approved request metadata
// may cross the handler. The message and field names are constants.
func logged(raw []byte, index, minimum int, observed *time.Time) []byte {
	var r reply
	must(json.Unmarshal(raw, &r))
	var out bytes.Buffer
	handler := slog.NewJSONHandler(&out, &slog.HandlerOptions{
		Level: slog.Level(minimum),
		ReplaceAttr: func(groups []string, a slog.Attr) slog.Attr {
			if len(groups) == 0 || a.Key == "index" || a.Key == "empty" || a.Key == "layers" || a.Key == "observed" {
				return a
			}
			return slog.String(a.Key, "[REDACTED]")
		},
	})
	message, level := "query", slog.LevelInfo
	attrs := []slog.Attr{slog.Int("index", index)}
	if r.Type != "" {
		if r.Type != "about:blank" || r.Status < 400 || r.Title == "" || http.StatusText(r.Status) != r.Title {
			panic("unexpected problem response")
		}
		r.Error = true
	}
	if r.Today {
		message = "today"
	} else if r.Chapter != "" {
		message = "chapter"
	} else if r.Error {
		message, level = "rejected", slog.LevelWarn
	} else {
		attrs = append(attrs, slog.String("key", r.Key), slog.String("next", r.Next), slog.Int64("layers", r.Layers), slog.Bool("empty", r.Empty))
	}
	if observed != nil {
		attrs = append(attrs, slog.Time("observed", *observed))
	}
	ctx := context.Background()
	if !handler.Enabled(ctx, level) {
		return nil
	}
	record := slog.NewRecord(time.Time{}, level, message, 0)
	record.AddAttrs(slog.GroupAttrs("props", attrs...))
	must(handler.Handle(ctx, record))
	var canonical map[string]any
	// Preserve every signed Int64, including counts wider than 53 bits.
	decoder := json.NewDecoder(&out)
	decoder.UseNumber()
	must(decoder.Decode(&canonical))
	data, err := json.Marshal(canonical)
	must(err)
	return append(data, '\n')
}

type settings struct{ minimum, total, line, cancel int }

func reference(rows [][]byte, s settings, invalid bool, observed *time.Time) ([]byte, string) {
	var out bytes.Buffer
	sent, filtered := 0, 0
	done := func(reason string) ([]byte, string) {
		return out.Bytes(), fmt.Sprintf("%d/%d/%d/%d/%s", sent, filtered, out.Len(), s.total-out.Len(), reason)
	}
	for i, raw := range rows {
		if i == 64 {
			return done("too many replies")
		}
		if invalid && i == len(rows)-1 {
			return done("invalid reply")
		}
		if s.cancel > 0 && i+1 >= s.cancel {
			return done("cancelled")
		}
		line := logged(raw, i+1, s.minimum, observed)
		if line == nil {
			filtered++
			continue
		}
		if len(line) > s.line {
			return done("JSON byte budget")
		}
		if out.Len()+len(line) > s.total {
			return done("log delivery budget")
		}
		sent++
		out.Write(line)
	}
	return done("")
}

func trial(name string, rows [][]byte, s settings, transfer int, invalid bool) {
	trialAt(name, rows, s, transfer, invalid, "", true)
}

func trialAt(name string, rows [][]byte, s settings, transfer int, invalid bool, stamp string, acceptable bool) {
	dir := filepath.Join(filepath.Dir(os.Args[1]), name)
	must(os.Mkdir(dir, 0700))
	policy := fmt.Sprintf("{\"version\":1,\"maxTransfer\":%d,\"readers\":{\"replies\":\"raw\"},\"writers\":{\"log\":\"events\"}}", transfer)
	must(os.WriteFile(filepath.Join(dir, "policy"), []byte(policy), 0600))
	header := fmt.Sprintf("{\"minimum\":%d,\"total\":%d,\"line\":%d,\"cancel\":%d}\n", s.minimum, s.total, s.line, s.cancel)
	var observed *time.Time
	if stamp != "" {
		header = strings.TrimSuffix(header, "}\n") + ",\"observed\":" + stamp + "}\n"
		if acceptable {
			var spelling string
			must(json.Unmarshal([]byte(stamp), &spelling))
			v, err := time.Parse(time.RFC3339Nano, spelling)
			must(err)
			observed = &v
		}
	}
	raw := append([]byte(header), bytes.Join(rows, []byte("\n"))...)
	must(os.WriteFile(filepath.Join(dir, "raw"), raw, 0600))

	expected, summary := reference(rows, s, invalid, observed)
	if !acceptable {
		expected = nil
		summary = "0/0/0/0/invalid settings"
	}
	cmd := exec.Command("node", os.Args[1], "--grants", "policy", "--audit-grants")
	cmd.Dir = dir
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	stdout, err := cmd.Output()
	if err != nil {
		panic(stderr.String())
	}
	var audit struct{ Opened, Closed, Active, Automatic, Writes int }
	must(json.Unmarshal(stderr.Bytes(), &audit))
	actual, err := os.ReadFile(filepath.Join(dir, "events"))
	must(err)
	if audit.Opened != 2 || audit.Closed != 2 || audit.Active != 0 || audit.Automatic != 0 ||
		(transfer == 1 && audit.Writes != len(actual)) || (len(actual) == 0 && audit.Writes != 0) {
		panic(fmt.Sprintf("%s writer audit %s", name, stderr.String()))
	}
	if !bytes.Equal(actual, expected) || strings.TrimSpace(string(stdout)) != summary {
		panic(fmt.Sprintf("%s unexpected delivery, wanted %s got %s", name, summary, stdout))
	}
}

func main() {
	raw, err := os.ReadFile(os.Args[2])
	must(err)
	rows := bytes.Split(bytes.TrimSuffix(raw, []byte("\n")), []byte("\n"))
	if len(rows) != 23 || !bytes.Contains(raw, []byte("John 3:16")) || !bytes.Contains(raw, []byte("script")) {
		panic("missing real query replies")
	}
	if !bytes.Equal(rows[13], []byte(`{"today":true}`)) || !bytes.Equal(rows[14], []byte(`{"book":"文","chapter":"A?B#C"}`)) {
		panic("missing non-query successes")
	}
	first := len(logged(rows[0], 1, 0, nil))
	full := settings{0, 65536, 1024, 0}
	trial("normal", rows, full, 4096, false)
	typed, err := os.ReadFile(os.Args[3])
	must(err)
	problems := bytes.Split(bytes.TrimSuffix(typed, []byte("\n")), []byte("\n"))
	if len(problems) != 23 || !bytes.Contains(typed, []byte(`"status":400`)) || !bytes.Contains(typed, []byte(`"status":404`)) {
		panic("missing real HTTP problems")
	}
	trial("typed", problems, full, 1, false)
	trial("combined", append(rows, problems...), full, 7, false)
	trial("exponentStatus", [][]byte{rows[0], []byte(`{"status":4e2,"type":"about:blank","title":"Bad Request"}`)}, full, 1, true)
	trial("wrongTitle", [][]byte{rows[0], []byte(`{"status":400,"type":"about:blank","title":"Not Found"}`)}, full, 1, true)
	trial("badDetail", [][]byte{rows[0], []byte(`{"status":404,"type":"about:blank","title":"Not Found","detail":null}`)}, full, 1, true)
	trial("mixed", [][]byte{rows[0], []byte(`{"status":404,"type":"about:blank","title":"Not Found","error":true}`)}, full, 1, true)
	trial("mixedSuccess", [][]byte{rows[0], []byte(`{"key":"x","layers":0,"empty":false,"type":"about:blank"}`)}, full, 1, true)
	add := func(field string) []byte {
		return append(bytes.Clone(rows[0][:len(rows[0])-1]), []byte(","+field+"}")...)
	}
	trial("explicitFalse", [][]byte{add(`"error":false`)}, full, 3, false)
	mutate := func(name, old, value string) {
		if !bytes.Contains(rows[0], []byte(old)) {
			panic("absent test field " + name)
		}
		trial(name, [][]byte{rows[0], bytes.Replace(rows[0], []byte(old), []byte(value), 1)}, full, 3, true)
	}
	mutate("extraQuery", `"key":`, `"extra":true,"key":`)
	var hidden map[string]json.RawMessage
	must(json.Unmarshal(rows[0], &hidden))
	mutate("badNext", `"next":`+string(hidden["next"]), `"next":99`)
	trial("partial", [][]byte{rows[0], []byte(`{"key":"x","layers":1,"empty":false}`)}, full, 3, true)
	trial("mixedRoles", [][]byte{rows[0], add(`"chapter":"1"`)}, full, 3, true)
	trial("malformedFlag", [][]byte{rows[0], add(`"error":"false"`)}, full, 1, true)
	trial("badToday", [][]byte{rows[0], []byte(`{"today":false}`)}, full, 3, true)
	trial("badChapter", [][]byte{rows[0], []byte(`{"book":"文","chapter":1}`)}, full, 3, true)
	trialAt("unknownSetting", rows, full, 2, false, `"2027-01-01T00:00:00Z","debug":true`, false)
	// Header limits are checked even on empty or fully filtered input.
	trialAt("lineZero", nil, settings{0, 65536, 0, 0}, 1, false, "", false)
	trialAt("lineOverflow", rows[:1], settings{8, 65536, 1048577, 0}, 1, false, "", false)
	trialAt("lineNegative", rows[:1], settings{0, 65536, -1, 0}, 1, false, "", false)
	trialAt("totalNegative", nil, settings{0, -1, 1024, 0}, 1, false, "", false)
	trialAt("totalOverflow", nil, settings{0, 33554433, 1024, 0}, 1, false, "", false)
	trialAt("cancelNegative", nil, settings{0, 65536, 1024, -1}, 1, false, "", false)
	trial("lineOne", rows[:1], settings{0, 65536, 1, 0}, 1, false)
	trial("ceilings", rows[:1], settings{0, 33554432, 1048576, 0}, 1, false)
	wide := bytes.Replace(rows[0], []byte(`"layers":0`), []byte(`"layers":9007199254740993`), 1)
	maximum := bytes.Replace(rows[0], []byte(`"layers":0`), []byte(`"layers":9223372036854775807`), 1)
	trial("wideLayers", [][]byte{wide, maximum}, full, 1, false)
	mutate("negativeLayers", `"layers":0`, `"layers":-1`)
	mutate("caseFoldedKey", `"key":`, `"Key":`)
	mutate("nulKey", `"key":`, `"key\u0000":`)
	trial("escapedKey", [][]byte{bytes.Replace(rows[0], []byte(`"key":`), []byte(`"\u006bey":`), 1)}, full, 1, false)
	trial("hiddenDuplicate", [][]byte{rows[0], add(`"n\u0065xt":"another"`)}, full, 1, true)
	trial("shortTransfers", rows, full, 1, false)
	trial("exact", rows[:1], settings{0, first, first, 0}, 3, false)
	trial("shortBudget", rows, settings{0, first*2 - 2, 1024, 0}, 1, false)
	trial("shortLine", rows, settings{0, 65536, first - 1, 0}, 2, false)
	trial("zero", rows, settings{0, 0, 1024, 0}, 1, false)
	trial("filtered", rows, settings{4, 65536, 1024, 0}, 1, false)
	trial("quiet", rows, settings{8, 0, 1024, 0}, 1, false)
	trial("stop", rows, settings{0, 65536, 1024, 4}, 1, false)
	trial("cancelFiltered", rows, settings{8, 65536, 1024, 1}, 8, false)
	trial("truncated", [][]byte{rows[0], []byte("{")}, full, 1, true)
	trial("duplicate", [][]byte{rows[0], []byte(`{"error":true,"error":false}`)}, full, 1, true)
	trial("escapedDuplicate", [][]byte{rows[0], []byte(`{"error":true,"\u0065rror":false}`)}, full, 2, true)
	trial("nestedKeys", [][]byte{[]byte(`{"error":true,"info":{"error":1,"error":2}}`)}, full, 2, true)
	trialAt("repeatedSetting", rows, full, 1, false, `"2027-01-01T00:00:00Z","\u0074otal":1`, false)
	mutate("layerExponent", `"layers":0`, `"layers":1e0`)
	mutate("layerDecimal", `"layers":0`, `"layers":1.0`)
	mutate("layerOverflow", `"layers":0`, `"layers":9223372036854775808`)
	mutate("wrongType", `"empty":true`, `"empty":"true"`)
	repeated := make([][]byte, 65)
	for i := range repeated {
		repeated[i] = rows[i%len(rows)]
	}
	trial("bounded", repeated, full, 32, false)
	trialAt("timestamp", rows, full, 4096, false, `"1969-12-31T23:59:59.000000001Z"`, true)
	trialAt("localTime", rows, full, 1, false, `"2026-12-31T19:00:00.123400000-05:00"`, true)
	trialAt("plusZero", rows, full, 3, false, `"2027-01-01T00:00:00+00:00"`, true)
	trialAt("withTimeShort", rows[:1], settings{0, first, first, 0}, 3, false, `"2027-01-01T00:00:00Z"`, true)
	trialAt("stampEmpty", rows, full, 1, false, `""`, false)
	trialAt("stampNull", rows, full, 1, false, `null`, false)
	trialAt("unknownTime", rows, full, 1, false, `"2026-12-31T19:00:00-00:00"`, false)
	trialAt("stampRange", rows, full, 1, false, `"2026-02-29T00:00:00Z"`, false)
	fmt.Println("46 checked HTTP replies, 58 bounded delivery cases and Go slog.Time output passed")
}
