# stack-play

[![ci](https://github.com/opennms-forge/stack-play/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/opennms-forge/stack-play/actions/workflows/ci.yml?query=branch%3Amain)
[![OpenNMS](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fopennms-forge%2Fstack-play%2Fmain%2Ffull-stack%2Fcompose.yml&search=opennms%2Fhorizon%3A(%5CS%2B)&replace=%241&label=OpenNMS)](full-stack/compose.yml)
[![PostgreSQL](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fopennms-forge%2Fstack-play%2Fmain%2Ffull-stack%2Fcompose.yml&search=docker.io%2Fpostgres%3A(%5CS%2B)&replace=%241&label=PostgreSQL)](full-stack/compose.yml)
[![Grafana](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fopennms-forge%2Fstack-play%2Fmain%2Ffull-stack%2Fcompose.yml&search=grafana%2Fgrafana%3A(%5CS%2B)&replace=%241&label=Grafana)](full-stack/compose.yml)
[![Elasticsearch](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fopennms-forge%2Fstack-play%2Fmain%2Ffull-stack%2Fcompose.yml&search=elasticsearch%2Felasticsearch%3A(%5CS%2B)&replace=%241&label=Elasticsearch)](full-stack/compose.yml)
[![Kafka](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fopennms-forge%2Fstack-play%2Fmain%2Ffull-stack%2Fcompose.yml&search=apache%2Fkafka%3A(%5CS%2B)&replace=%241&label=Kafka)](full-stack/compose.yml)

Docker Compose stacks for local labs and for trying things out.
They cover the basics to get a stack up and running and are not meant for production.

## Usage

You need Docker with the Compose plugin v2 or later, or [Podman](#podman).
Each directory is a self-contained stack.
Change into it and start it:

```bash
cd minimal-horizon
docker compose up -d --wait
```

The web UI is available at <http://localhost:8980/opennms> with the login `admin`/`admin`.
Stacks publish the same host ports, so run one at a time.

Remove a stack including its data with `docker compose down -v`.

## Podman

The stacks also run with rootless Podman and SELinux in enforcing mode.
You need `podman-compose`, which is in EPEL for CentOS Stream and RHEL.
Start a stack as a regular user:

```bash
cd minimal-horizon
podman-compose up -d
```

The command returns when the last container has started, which can be before it is healthy.
Check the status with `podman ps -a`.

The containers stop when you log out.
Run `loginctl enable-linger` once to keep them running.

If the command does not return, it waits for a container that did not become healthy or could not be created.
Run `podman ps -a` in a second terminal:

- An unhealthy container is listed. Read its log with `podman logs <name>`.
- A container that is missing could not be created, for example because its image could not be pulled. The error is in the output of `podman-compose up`.

Rootless Podman replaces the sender address of incoming traps, syslog messages and flows with an internal one.
Horizon then cannot assign them to the node that sent them.
Use Docker if you send data from real devices.

Remove a stack including its data with `podman-compose down -v`.

## Versions

The stacks run OpenNMS Horizon, Minion and Sentinel with PostgreSQL 19.
The exception is `minimal-bmp`, which uses PostgreSQL 18 because TimescaleDB has no PostgreSQL 19 image yet.

Each `compose.yml` pins its container images to exact version tags.
To run a different version, change the tag there or [override it](#use-a-different-image).
Renovate opens pull requests for new versions every Wednesday.

The containers use the time zone UTC.
Set `TIMEZONE` to change it, except in `grafana-flow-stack`, which is fixed to UTC:

```bash
TIMEZONE=Europe/Berlin docker compose up -d
```

### PostgreSQL 19

Horizon 37.0.0 accepts PostgreSQL versions from 14.0 up to, but not including, the value of `opennms.postgresql.maxVersion`.
The default is `19.0`, which rejects PostgreSQL 19.
The stacks set it to `20`.

The property is passed with `JAVA_TOOL_OPTIONS`.
A file in `etc/opennms.properties.d` has no effect, because the installer runs the version check and does not read that directory.

## The full-stack

`full-stack` separates storage and flow processing from Core:

- **Time series**: Core writes metrics to VictoriaMetrics with the [Prometheus RemoteWrite plugin](https://github.com/OpenNMS-Plugins/opennms-prometheus-remotewrite-plugin) and reads them back from there. It does not write RRD files.
- **Flows**: Minion receives flows on UDP port 4729 and sends them to Kafka. Sentinel consumes them and writes them to Elasticsearch. Core only queries them.

The plugin ships with Horizon since 37.0.0 and only has to be enabled, which `etc/featuresBoot.d/prometheus-remotewrite.boot` in the overlay does.

Minion accepts NetFlow v5, NetFlow v9, IPFIX and sFlow.
Sentinel has one adapter file per protocol in `container-fs/sentinel/etc-overlay`.

## Flows in OpenSearch

[`grafana-flow-stack-opensearch`](grafana-flow-stack-opensearch/README.md) is `grafana-flow-stack` with OpenSearch instead of Elasticsearch.
Horizon can store flows in OpenSearch since version 37.

## Upgrading existing stacks

Earlier versions of these stacks used PostgreSQL 15 and configured Horizon and Minion with confd.
Their volumes do not work with the current stacks.
If you don't need the data, remove the volumes before you pull this version:

```bash
docker compose down -v
```

If you need the data, export the database with `pg_dump` from the old stack first.

Horizon and Minion 37 no longer read `horizon-config.yaml` and `minion-config.yaml`.
Minion refuses to start if `minion-config.yaml` is mounted.
Use environment variables or files in the `etc` overlay directory instead.

SNMP traps and syslog use host ports above 1024, because rootless Podman cannot publish lower ones.
In `grafana-flow-stack`, `minimal-flows` and `minimal-minion-grpc`, the trap port changed from 162 to 1162.
In `minimal-minion-grpc`, the syslog port changed from 514 to 1514.
Change the port on devices that send to these stacks.

`full-stack` and `minimal-horizon-cortex` no longer download the RemoteWrite plugin, because it ships with Horizon.
Delete the downloaded `*.kar` file in `container-fs/horizon/opt/opennms/deploy`.

## Checks

Validate all Compose files:

```bash
make check
```

Start one stack, check that it becomes healthy and stays up, and remove it again:

```bash
make smoke STACK=minimal-horizon
```

Add `ENGINE=podman` to do the same with Podman.

Stop other stacks first, because they publish the same host ports.
For each pull request, GitHub Actions starts the stacks it changes, once with Docker and once with Podman.
`standalone-minion` is the exception, because it needs a Core to connect to.
The runners do not use SELinux, so a bind mount without `:z` passes there.

## Use a different image

Use a `compose.override.yml` to customize a stack without changing `compose.yml`.
This example runs an OCI image from the CircleCI pipeline instead of one from DockerHub.

Download a `horizon.oci` artifact from a branch in [CircleCI](https://app.circleci.com/pipelines/github/OpenNMS/opennms).
The `horizon-rpm-build` job creates it.
Load it with `docker image load -i horizon.oci`, which adds the tag `horizon:latest`.

Create a `compose.override.yml` in the stack directory:

```yaml
---
services:
  horizon:
    image: horizon:latest
```

Start the stack with `docker compose up -d`.
