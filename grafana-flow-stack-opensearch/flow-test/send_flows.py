# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Registers this container as a node in Horizon and sends it an hour of NetFlow v5 test flows."""
import base64
import json
import random
import socket
import struct
import sys
import time
import urllib.error
import urllib.request
from collections.abc import Callable, Iterator
from typing import Any, NamedTuple

HORIZON = "http://core:8980/opennms"
AUTHORIZATION = "Basic " + base64.b64encode(b"admin:admin").decode()
COLLECTOR = ("core", 9999)
NODE = "flow-test"  # foreign source, foreign ID and label
TIMEOUT_SECONDS = 120

# How long the simulated router claims to run. Flows cannot start before that.
UPTIME_MS = 3_600_000

CLIENTS, SERVERS = 1, 2  # ifIndex of the two interfaces
TCP, UDP = 6, 17


class Flow(NamedTuple):
    src: str
    dst: str
    src_port: int
    dst_port: int
    proto: int
    octets: int
    packets: int
    input: int
    output: int
    duration_ms: int


def packet(sent_at: int, flows: list[Flow], sequence: int) -> bytes:
    """Returns a NetFlow v5 datagram with up to 30 flows that all ended at sent_at, in Unix seconds.

    sequence is the number of flows the router sent before this datagram.
    """
    header = struct.pack("!HHIIIIBBH", 5, len(flows), UPTIME_MS, sent_at, 0, sequence, 0, 0, 0)
    return header + b"".join(
        struct.pack(
            "!4s4s4sHHIIIIHHBBBBHHBBH",
            socket.inet_aton(f.src), socket.inet_aton(f.dst), bytes(4), f.input, f.output,
            f.packets, f.octets, UPTIME_MS - f.duration_ms, UPTIME_MS, f.src_port, f.dst_port,
            0, 0, f.proto, 0, 0, 0, 24, 24, 0)
        for f in flows)


def history(now: int) -> Iterator[bytes]:
    """Yields one datagram for each minute of the hour before now, in Unix seconds, oldest first."""
    rng = random.Random(0)
    applications = [  # server, port, protocol, largest response in bytes
        ("192.0.2.10", 22, TCP, 200_000),
        ("192.0.2.53", 53, UDP, 4_000),
        ("192.0.2.80", 80, TCP, 1_000_000),
        ("192.0.2.80", 443, TCP, 5_000_000),
    ]
    sequence = 0
    for minute in range(59, -1, -1):
        flows = []
        for server, port, proto, largest in applications:
            client, client_port = f"10.0.0.{rng.randint(1, 3)}", rng.randint(49152, 65535)
            response = rng.randint(largest // 4, largest)
            request = response // 10
            duration_ms = rng.randint(1_000, 59_000)
            flows += [
                Flow(client, server, client_port, port, proto, request, request // 1000 + 1,
                     CLIENTS, SERVERS, duration_ms),
                Flow(server, client, port, client_port, proto, response, response // 1000 + 1,
                     SERVERS, CLIENTS, duration_ms),
            ]
        yield packet(now - 60 * minute, flows, sequence)
        sequence += len(flows)


def request(method: str, path: str, body: Any = None) -> Any:
    """Calls the REST API of Horizon and returns the decoded JSON, or None if there is none.

    A GET of something that does not exist also returns None. Other errors end the script.
    """
    url = HORIZON + path
    headers = {"Authorization": AUTHORIZATION, "Accept": "application/json", "Content-Type": "application/json"}
    data = None if body is None else json.dumps(body).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data, headers, method=method), timeout=60) as response:
            content = response.read()
    except urllib.error.HTTPError as error:
        if method == "GET" and error.code == 404:
            return None
        sys.exit(f"{method} {url} failed: {error.code} {error.reason}")
    except OSError as error:
        sys.exit(f"{method} {url} failed: {error}")
    return json.loads(content) if content else None


def wait_for(condition: Callable[[], bool], failure: str) -> None:
    """Checks the condition every 5 seconds. Ends the script with the failure message after 2 minutes."""
    deadline = time.monotonic() + TIMEOUT_SECONDS
    while not condition():
        if time.monotonic() > deadline:
            sys.exit(failure)
        time.sleep(5)


def own_address() -> str:
    """Returns the address that Horizon sees as the sender of the flows."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect(COLLECTOR)
        return probe.getsockname()[0]


def register(address: str) -> int:
    """Makes Horizon assign flows from the address to the test node, and returns the node ID."""
    # Without SNMP on this container, each scan would delete the SNMP interfaces added below
    request("POST", "/rest/foreignSources", {"name": NODE, "scan-interval": "-1", "detectors": [], "policies": []})
    request("POST", "/rest/requisitions", {
        "foreign-source": NODE,
        "node": [{
            "foreign-id": NODE,
            "node-label": NODE,
            "interface": [{"ip-addr": address, "snmp-primary": "N", "status": 1}],
        }],
    })
    request("PUT", f"/rest/requisitions/{NODE}/import?rescanExisting=dbonly")

    node = f"/api/v2/nodes/{NODE}:{NODE}"

    # The node keeps the addresses of earlier runs
    def has_address() -> bool:
        interfaces = request("GET", f"{node}/ipinterfaces?limit=0") or {"ipInterface": []}
        return address in [i["ipAddress"] for i in interfaces["ipInterface"]]

    wait_for(has_address, f"Horizon did not import the node {NODE}. Check the logs of core.")

    # Horizon only marks interfaces it knows as having flows, and Grafana only offers marked ones.
    # A second POST for the same ifIndex would create a duplicate.
    for index, name in ((CLIENTS, "clients"), (SERVERS, "servers")):
        if request("GET", f"{node}/snmpinterfaces/{index}") is None:
            request("POST", f"{node}/snmpinterfaces", {"ifIndex": index, "ifName": name, "ifDescr": name})
    return int(request("GET", node)["id"])


def main() -> None:
    started = int(time.time())
    address = own_address()
    node_id = register(address)
    print(f"Node {NODE} has the ID {node_id} and the address {address}")

    # Not connected, because a connected socket fails while Horizon does not listen yet
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as router:
        # Horizon learns the address of a new node from an event and would store earlier flows
        # without a node. Send single flows until one comes back from OpenSearch with the node.
        def flow_arrived() -> bool:
            flow = Flow("10.0.0.1", "192.0.2.80", 49152, 443, TCP, 1000, 1, CLIENTS, SERVERS, 1000)
            router.sendto(packet(int(time.time()), [flow], 0), COLLECTOR)
            summary = request("GET", f"/rest/flows/applications?N=10&start={started * 1000}&exporterNode={node_id}")
            return bool(summary and summary["rows"])

        print("Waiting for the first flow to arrive in OpenSearch")
        wait_for(flow_arrived, "No flows arrived in OpenSearch. Check the logs of core and opensearch.")

        datagrams = list(history(int(time.time())))
        for datagram in datagrams:
            router.sendto(datagram, COLLECTOR)
            time.sleep(0.01)  # Do not overrun the receive buffer of Horizon
    flows = sum(int.from_bytes(datagram[2:4]) for datagram in datagrams)
    print(f"Sent {flows} flows for the last hour. Grafana shows them at http://localhost:3000")


if __name__ == "__main__":
    main()
