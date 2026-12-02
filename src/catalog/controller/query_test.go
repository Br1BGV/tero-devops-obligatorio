package controller

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestGetQueryIntUsesDefaultWhenMissing(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ctx, _ := gin.CreateTestContext(httptest.NewRecorder())
	ctx.Request = httptest.NewRequest(http.MethodGet, "/catalog/products", nil)

	got, err := getQueryInt("page", 1, ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got != 1 {
		t.Fatalf("page = %d, want 1", got)
	}
}

func TestGetQueryIntParsesValue(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ctx, _ := gin.CreateTestContext(httptest.NewRecorder())
	ctx.Request = httptest.NewRequest(http.MethodGet, "/catalog/products?page=3", nil)

	got, err := getQueryInt("page", 1, ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got != 3 {
		t.Fatalf("page = %d, want 3", got)
	}
}
