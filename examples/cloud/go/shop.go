// A local shop client. The broker owns the queues across process exits.
package main

import (
	"bytes"
	"fmt"
	"io"
	"net/http"
	"os"
	"time"
)

func run(args []string) error {
	base := os.Getenv("BASE")
	if base == "" {
		return fmt.Errorf("set BASE to the URL printed by wvl up --local")
	}
	var path string
	var payload []byte
	want := http.StatusOK
	switch {
	case len(args) == 2 && args[0] == "order":
		path = "/topics/orders"
		payload = []byte(args[1])
		want = http.StatusAccepted
	case len(args) == 1 && (args[0] == "billing" || args[0] == "stock"):
		path = "/subscriptions/" + args[0]
	default:
		return fmt.Errorf("usage: shop order ID | shop billing | shop stock")
	}
	client := http.Client{Timeout: 5 * time.Second}
	resp, err := client.Post(base+path, "application/octet-stream",
		bytes.NewReader(payload))
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNoContent {
		return fmt.Errorf("no pending orders")
	}
	if resp.StatusCode != want {
		return fmt.Errorf("%s returned %s", path, resp.Status)
	}
	if want == http.StatusOK {
		_, err = io.Copy(os.Stdout, resp.Body)
	}
	return err
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
