# Usage

Start the stack with `docker compose up -d`.

The first start needs internet access.
The `tss-plugin` service downloads the [OpenNMS Cortex Time Series plugin](https://github.com/OpenNMS/opennms-cortex-tss-plugin) and verifies its checksum.
The stack stays on v2.0.6, because later releases do not include the Cortex plugin.

Check that the feature is started:

```
ssh admin@karaflocal -p 8101 "feature:list | grep opennms-plugins-cortex-tss"
Warning: Permanently added '[127.0.0.1]:8101' (RSA) to the list of known hosts.
Password authentication
Password:
opennms-plugins-cortex-tss                  | 1.0.0.SNAPSHOT   | x        | Started     | openmms-plugins-cortex-tss-features | OpenNMS :: Plugins :: Cortex TSS
```
