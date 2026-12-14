import 'dart:io';

import 'package:fl_clash/freevpn/tcp_ping.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('displayNodeName', () {
    test('strips legacy branding', () {
      expect(displayNodeName('CF官方优选3'), '线路3');
      expect(displayNodeName('🇯🇵 CF官方优选 3'), '🇯🇵 线路 3');
      expect(displayNodeName('CF-日本'), '日本');
    });

    test('keeps current names and words containing CF', () {
      expect(displayNodeName('🇯🇵 日本线路 3'), '🇯🇵 日本线路 3');
      expect(displayNodeName('SCF节点'), 'SCF节点');
    });
  });

  test('displayGroupName and displayProxyType are display-only labels', () {
    expect(displayGroupName('PROXY'), '线路选择');
    expect(displayProxyType('Selector'), '手动选择');
    expect(displayProxyType('URLTest'), '智能选择');
    expect(displayProxyType('Vless'), 'Vless');
  });

  group('parseProxyTargets', () {
    test('reads name, server and port from profile YAML', () {
      final targets = parseProxyTargets('''
proxies:
  - name: 🇯🇵 日本线路 3
    type: vless
    server: node.example.com
    port: 443
  - name: 🇺🇸 美国线路 1
    type: trojan
    server: 203.0.113.7
    port: "8443"
proxy-groups:
  - name: PROXY
    type: select
''');
      expect(targets, hasLength(2));
      expect(targets.first.name, '🇯🇵 日本线路 3');
      expect(targets.first.server, 'node.example.com');
      expect(targets.first.port, 443);
      expect(targets.last.port, 8443);
    });

    test('skips incomplete and duplicate entries', () {
      final targets = parseProxyTargets('''
proxies:
  - name: a
    server: a.example.com
  - name: b
    port: 443
  - name: c
    server: c.example.com
    port: 0
  - name: d
    server: d.example.com
    port: 443
  - name: d
    server: other.example.com
    port: 8443
''');
      expect(targets.map((target) => target.name), ['d']);
    });

    test('returns empty for malformed YAML', () {
      expect(parseProxyTargets(''), isEmpty);
      expect(parseProxyTargets('proxies: [unclosed'), isEmpty);
      expect(parseProxyTargets('- just\n- a\n- list'), isEmpty);
    });
  });

  test('fastestPingNode picks the lowest reachable time', () {
    expect(fastestPingNode({'a': 120, 'b': null, 'c': 80}), 'c');
    expect(fastestPingNode({'a': null, 'b': null}), isNull);
    expect(fastestPingNode(const {}), isNull);
  });

  test('rankedPingNodes orders reachable nodes fastest first', () {
    expect(rankedPingNodes({'a': 120, 'b': null, 'c': 80, 'd': 200}), [
      'c',
      'a',
      'd',
    ]);
    expect(rankedPingNodes({'a': null}), isEmpty);
    expect(rankedPingNodes(const {}), isEmpty);
  });

  test('tcpPingMs measures a reachable endpoint and fails closed', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final reachable = TcpPingTarget(
      name: 'local',
      server: '127.0.0.1',
      port: server.port,
    );
    expect(await tcpPingMs(reachable), isNotNull);
    final closedPort = server.port;
    await server.close();
    final unreachable = TcpPingTarget(
      name: 'closed',
      server: '127.0.0.1',
      port: closedPort,
    );
    expect(
      await tcpPingMs(unreachable, timeout: const Duration(milliseconds: 500)),
      isNull,
    );
  });
}
