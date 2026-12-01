FROM golang:1.24 AS builder
WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -o /out/orders .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=builder /out/orders /orders
USER nonroot:nonroot
EXPOSE 8080
CMD ["/orders"]
