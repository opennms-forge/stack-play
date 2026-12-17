# stack-play

Docker Compose stacks for local labs and for trying things out.
They cover the basics to get a stack up and running and are not meant for production.

For production-ready deployments with Kubernetes, see [OpenNMS Kubernetes](https://github.com/OpenNMS/opennms-drift-kubernetes).

## Usage

You need Docker with the Compose plugin v2 or later.
Each directory is a self-contained stack.
Change into it and start it:

```bash
cd minimal-horizon
docker compose up -d --wait
```

The web UI is available at <http://localhost:8980/opennms> with the login `admin`/`admin`.
Stacks publish the same host ports, so run one at a time.

Remove a stack including its data with `docker compose down -v`.

## Versions

The stacks run OpenNMS Horizon and Minion 37.0.0 with PostgreSQL 19.
Two stacks differ:

* `minimal-bmp` uses PostgreSQL 18, because TimescaleDB has no PostgreSQL 19 image yet.
* `victorialogs-e2e-lab` needs a Horizon image built from a branch, see its [README](victorialogs-e2e-lab/README.md).

Each `compose.yml` pins its container images to exact version tags.
To run a different version, change the tag there or [override it](#use-a-different-image).

The containers use the time zone UTC.
Set `TIMEZONE` to change it, except in `grafana-flow-stack` and `victorialogs-e2e-lab`, which are fixed to UTC:

```bash
TIMEZONE=Europe/Berlin docker compose up -d
```

### PostgreSQL 19

Horizon 37.0.0 accepts PostgreSQL versions from 14.0 up to, but not including, the value of `opennms.postgresql.maxVersion`.
The default is `19.0`, which rejects PostgreSQL 19.
The stacks set it to `20`.

The property is passed with `JAVA_TOOL_OPTIONS`.
A file in `etc/opennms.properties.d` has no effect, because the installer runs the version check and does not read that directory.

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
