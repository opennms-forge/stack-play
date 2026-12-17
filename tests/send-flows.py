#!/usr/bin/env python3
# Copyright 2026 Ronny Trommer <ronny@no42.org>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests the NetFlow v5 packets of the flow-test service in grafana-flow-stack-opensearch."""
import pathlib
import socket
import struct
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).parents[1] / "grafana-flow-stack-opensearch/flow-test"))
from send_flows import Flow, history, packet  # noqa: E402

HEADER = struct.Struct("!HHIIIIBBH")
RECORD = struct.Struct("!4s4s4sHHIIIIHHBBBBHHBBH")
FLOW = Flow("10.0.0.1", "192.0.2.1", 50000, 443, 6, 1500, 3, 1, 2, 20000)


class PacketTest(unittest.TestCase):
    def test_header(self):
        data = packet(1_700_000_000, [FLOW, FLOW], 7)
        version, count, _, secs, nsecs, sequence, _, _, sampling = HEADER.unpack_from(data)
        self.assertEqual((version, count, secs, nsecs, sequence, sampling), (5, 2, 1_700_000_000, 0, 7, 0))
        self.assertEqual(len(data), 24 + 2 * 48)

    def test_record(self):
        data = packet(1_700_000_000, [FLOW], 0)
        uptime = HEADER.unpack_from(data)[2]
        r = RECORD.unpack_from(data, 24)
        self.assertEqual(r[0], socket.inet_aton("10.0.0.1"))
        self.assertEqual(r[1], socket.inet_aton("192.0.2.1"))
        self.assertEqual(r[3:7], (1, 2, 3, 1500))  # input, output, packets, octets
        self.assertEqual(r[7:9], (uptime - 20000, uptime))  # first, last
        self.assertEqual(r[9:11], (50000, 443))
        self.assertEqual(r[13], 6)  # protocol


class HistoryTest(unittest.TestCase):
    def test_covers_the_last_hour(self):
        now = 1_700_000_000
        headers = [HEADER.unpack_from(p) for p in history(now)]
        self.assertEqual([h[3] for h in headers], [now - 60 * m for m in range(59, -1, -1)])
        self.assertTrue(all(1 <= h[1] <= 30 for h in headers))

    def test_has_traffic_in_both_directions(self):
        records = [RECORD.unpack_from(p, 24 + 48 * i)
                   for p in history(1_700_000_000) for i in range(HEADER.unpack_from(p)[1])]
        self.assertEqual({(r[3], r[4]) for r in records}, {(1, 2), (2, 1)})
        self.assertLessEqual({22, 53, 80, 443}, {port for r in records for port in r[9:11]})


if __name__ == "__main__":
    unittest.main()
