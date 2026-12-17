# Usage

The KAR file in this repository is an empty placeholder.
Download the [OpenNMS Cortex Time Series plugin](https://github.com/OpenNMS/opennms-cortex-tss-plugin) before you start the stack:

```bash
curl -fL -o container-fs/horizon/opt/opennms/deploy/opennms-cortex-tss-plugin.kar \
  https://github.com/OpenNMS/opennms-cortex-tss-plugin/releases/download/v2.0.6/opennms-cortex-tss-plugin.kar
```

Start the stack with `docker compose up -d` and the feature opennms-plugin-cortex-tss should be started automatically via the features boot configuration:

```
ssh admin@karaflocal -p 8101 "feature:list | grep opennms-plugins-cortex-tss"
Warning: Permanently added '[127.0.0.1]:8101' (RSA) to the list of known hosts.
Password authentication
Password:
opennms-plugins-cortex-tss                  | 1.0.0.SNAPSHOT   | x        | Started     | openmms-plugins-cortex-tss-features | OpenNMS :: Plugins :: Cortex TSS
```
