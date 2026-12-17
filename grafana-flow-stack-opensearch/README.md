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
