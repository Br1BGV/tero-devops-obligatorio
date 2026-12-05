FROM golang:1.26 AS builder
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
# SQLite en memoria con un driver en Go puro (glebarez/sqlite): binario estático, sin cgo.
# La imagen final no trae libc ni libssl (hallazgos de ECR, EXC-002).
RUN CGO_ENABLED=0 GOOS=linux go build -o /out/catalog .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=builder /out/catalog /catalog
USER nonroot:nonroot
EXPOSE 8080
CMD ["/catalog"]
