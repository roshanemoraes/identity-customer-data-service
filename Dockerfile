# Copyright (c) (2025-2026), Choreo Labs LLC. (https://choreolabs.com).
#
# Choreo Labs licenses this file to you under the Apache License,
# Version 2.0 (the "License"); you may not use this file except
# in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing,
# software distributed under the License is distributed on an
# "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
# KIND, either express or implied.  See the License for the
# specific language governing permissions and limitations
# under the License.

# Allow overriding base images
ARG GO_BASE=golang:1.26.10
ARG RUNTIME_BASE=alpine:latest

# -------------------------
# Stage 1: Builder
# -------------------------
FROM --platform=$BUILDPLATFORM ${GO_BASE} AS builder

ARG TARGETOS
ARG TARGETARCH

# Install zip (Debian-based images)
RUN apt-get update && apt-get install -y zip && rm -rf /var/lib/apt/lists/*

# Build environment
ENV GO111MODULE=on \
    CGO_ENABLED=0 \
    GOOS=${TARGETOS} \
    GOARCH=${TARGETARCH}

WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

# Copy source
COPY . .

# Validate Makefile + run build
RUN test -f Makefile || (echo "ERROR: Makefile not found!" && exit 1) && \
    make build && \
    test -f target/.build/cds || (echo "ERROR: Build output target/.build/cds not found!" && exit 1)

# Listen on all interfaces; fails the build unless both addresses change.
RUN sed -i -E 's/^(  |    )host: 127\.0\.0\.1$/\1host: 0.0.0.0/' config/repository/conf/deployment.yaml && \
    test "$(grep -cE '^ +host: 0\.0\.0\.0$' config/repository/conf/deployment.yaml)" -eq 2 || \
    (echo "ERROR: Expected exactly two hosts, addr.host and sync.addr.host, at 0.0.0.0 in deployment.yaml!" && exit 1)

# -------------------------
# Stage 2: Runtime
# -------------------------
FROM ${RUNTIME_BASE}

RUN apk upgrade --no-cache

# -------------------------
# Create user/group with UID/GID 10001
# -------------------------
RUN addgroup -g 10001 appgroup && \
    adduser  -D -u 10001 -G appgroup appuser

# Use /app as the CDD home; deployments mount configuration and certificates under it
WORKDIR /app

# Copy binary + config
COPY --from=builder /app/target/.build/cds .
COPY --from=builder /app/config ./config
COPY --from=builder /app/config/repository ./repository
COPY --from=builder /app/dbscripts ./dbscripts
COPY --from=builder /app/version.txt .

# Ensure correct permissions
RUN chown -R 10001:10001 /app && \
    chmod 755 /app/cds

# Switch to non-root (UID/GID 10001)
USER 10001:10001

EXPOSE 8900 8901

CMD ["./cds"]
