# Grafana flow stack with OpenSearch

Horizon stores flows in OpenSearch, and Grafana shows them with the OpenNMS plugin.
Except for the database and its UI, the stack is the same as `grafana-flow-stack`.

Start it:

```bash
docker compose up -d --wait
```

| Service               | URL                             | Login           |
|-----------------------|---------------------------------|-----------------|
| Horizon               | <http://localhost:8980/opennms> | `admin`/`admin` |
| Grafana               | <http://localhost:3000>         | `admin`/`admin` |
| OpenSearch Dashboards | <http://localhost:5601>         | none            |
| OpenSearch            | <http://localhost:9200>         | none            |

The security plugin of OpenSearch is turned off, so everyone who can reach the ports can read and change the data.

Horizon receives NetFlow v5, NetFlow v9, IPFIX and sFlow on UDP port 9999.

## Create test flows

```bash
docker compose run --rm flow-test
```

With Podman, start the stack first and use this command instead.
Without `--no-deps`, podman-compose recreates the running services and the command fails.

```bash
podman-compose --profile flow-test run --rm --no-deps flow-test
```

It creates the node `flow-test` with the interfaces `clients` and `servers`.
Then it sends SSH, DNS, HTTP and HTTPS traffic as NetFlow v5, spread over the last hour.
Each run adds flows for the hour before it.

To see them in Grafana, open the dashboard *Flow Deep Dive*, which the OpenNMS plugin adds.

To see the stored documents in OpenSearch Dashboards, create an index pattern for `netflow-*` with the time field `@timestamp` and open *Discover*.

The command fails if OpenSearch is down or the first flow does not come back from it within two minutes.
