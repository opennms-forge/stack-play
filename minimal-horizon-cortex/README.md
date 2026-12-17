# Usage

Start the stack with `docker compose up -d`.

The first start needs internet access.
The `tss-plugin` service downloads the [Prometheus RemoteWrite plugin](https://github.com/OpenNMS-Plugins/opennms-prometheus-remotewrite-plugin) and verifies its checksum.
Core uses it to write metrics to Cortex and to read them back.

List the metrics that arrived in Cortex:

```bash
curl -s http://localhost:9009/prometheus/api/v1/label/__name__/values
```
