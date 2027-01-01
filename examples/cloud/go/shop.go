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
	var path string
	var payload []byte
	want := http.StatusOK
	switch {
	case len(args) == 1 && args[0] == "orders":
		fmt.Println("orders is a topic. It has no order history.")
		fmt.Println("Publish with shop order ID or shop orders ID.")
		fmt.Println("Read one message with shop billing or shop stock.")
		return nil
	case len(args) == 2 && (args[0] == "order" || args[0] == "orders"):
		if args[1] == "" {
			return fmt.Errorf("supply a nonempty order ID")
		}
		path = "/topics/orders"
		payload = []byte(args[1])
		want = http.StatusAccepted
	case len(args) == 1 && (args[0] == "billing" || args[0] == "stock"):
		path = "/subscriptions/" + args[0]
	default:
		return fmt.Errorf("usage: shop order ID | shop orders [ID] | shop billing | shop stock")
	}
	base := os.Getenv("BASE")
	if base == "" {
		return fmt.Errorf("set BASE to the URL printed by wvl up --local")
	}
	client := http.Client{Timeout: 5 * time.Second}
	resp, err := client.Post(base+path, "application/octet-stream",
		bytes.NewReader(payload))
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if want == http.StatusOK && resp.StatusCode == http.StatusNoContent {
		return fmt.Errorf("no pending orders")
	}
	if resp.StatusCode != want {
		return fmt.Errorf("%s returned %s", path, resp.Status)
	}
	if want == http.StatusAccepted {
		_, err = fmt.Println("Published", args[1])
		return err
	}
	if _, err = io.Copy(os.Stdout, resp.Body); err != nil {
		return err
	}
	_, err = fmt.Println()
	return err
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
