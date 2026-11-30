FROM golang:1.24 AS builder
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
# SQLite (modo in-memory) se compila con cgo, así que el binario no es estático.
RUN CGO_ENABLED=1 GOOS=linux go build -o /out/catalog .

FROM gcr.io/distroless/base-debian12:nonroot
COPY --from=builder /out/catalog /catalog
USER nonroot:nonroot
EXPOSE 8080
CMD ["/catalog"]
