import 'package:fl_clash/freevpn/backend_client.dart';
import 'package:flutter_test/flutter_test.dart';

FreeVpnClientConfig _config({
  int version = 3,
  int nodeCount = 2,
  List<String> names = const ['日本1', '美国1'],
  String yaml = 'proxies: []',
}) {
  return FreeVpnClientConfig(
    configVersion: version,
    tier: FreeVpnTier.free,
    selectionMode: FreeVpnSelectionMode.auto,
    canChooseNode: false,
    ads: const [],
    nodes: [
      for (final (index, name) in names.indexed)
        FreeVpnNodeInfo(id: index, name: name, tier: 'free'),
    ],
    nodeCount: nodeCount,
    clashConfigYaml: yaml,
  );
}

void main() {
  group('freeVpnNodeCount', () {
    test('prefers the server count, falls back to the node list', () {
      expect(freeVpnNodeCount(_config(nodeCount: 18, names: const [])), 18);
      expect(freeVpnNodeCount(_config(nodeCount: 0)), 2);
    });
  });

  group('freeVpnConfigUnchanged', () {
    test('identical config is unchanged', () {
      expect(freeVpnConfigUnchanged(_config(), _config()), isTrue);
    });

    test('cached meta without YAML or nodes still matches by version', () {
      final cached = _config(names: const [], yaml: '');
      expect(freeVpnConfigUnchanged(cached, _config()), isTrue);
    });

    test('version, count, names or YAML changes are detected', () {
      expect(freeVpnConfigUnchanged(_config(), _config(version: 4)), isFalse);
      expect(freeVpnConfigUnchanged(_config(), _config(nodeCount: 3)), isFalse);
      expect(
        freeVpnConfigUnchanged(
          _config(),
          _config(names: const ['日本1', '新加坡1']),
        ),
        isFalse,
      );
      expect(
        freeVpnConfigUnchanged(_config(), _config(yaml: 'proxies: [x]')),
        isFalse,
      );
      expect(freeVpnConfigUnchanged(null, _config()), isFalse);
    });
  });
}
