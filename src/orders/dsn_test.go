package main

import "testing"

func TestBuildDSNSplitsHostAndPort(t *testing.T) {
	t.Setenv("RETAIL_ORDERS_PERSISTENCE_ENDPOINT", "db:5432")
	t.Setenv("RETAIL_ORDERS_PERSISTENCE_USERNAME", "retail_user")
	t.Setenv("RETAIL_ORDERS_PERSISTENCE_PASSWORD", "secret")
	t.Setenv("RETAIL_ORDERS_PERSISTENCE_NAME", "orders")

	got := buildDSN()
	want := "host=db port=5432 user=retail_user password=secret dbname=orders sslmode=disable"
	if got != want {
		t.Fatalf("dsn = %q, want %q", got, want)
	}
}
