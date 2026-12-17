# Usage

Start the stack with `docker compose up -d`.

Core writes metrics to Cortex and reads them back with the [Prometheus RemoteWrite plugin](https://github.com/OpenNMS-Plugins/opennms-prometheus-remotewrite-plugin), which ships with Horizon since 37.0.0.

List the metrics that arrived in Cortex:

```bash
curl -s http://localhost:9009/prometheus/api/v1/label/__name__/values
```
