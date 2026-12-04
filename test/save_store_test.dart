import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  group('SaveStore', () {
    test('reads back what it wrote, section by section', () async {
      final store = SaveStore(await prefsWith({}));
      await store.write('settings', {'showMap': true});
      await store.write('nursery', {'dewdrops': 3});
      expect(store.read('settings'), {'showMap': true});
      expect(store.read('nursery'), {'dewdrops': 3});
      expect(store.read('missing'), isEmpty);
    });

    test('a broken save reads as empty instead of crashing', () async {
      for (final raw in ['not json', '[1, 2]', '{"settings": 4}', '']) {
        final store = SaveStore(await prefsWith({SaveStore.defaultKey: raw}));
        expect(store.read('settings'), isEmpty, reason: raw);
      }
    });

    test('keeps sections it does not know', () async {
      final store = SaveStore(
        await prefsWith({SaveStore.defaultKey: '{"future": {"a": 1}}'}),
      );
      await store.write('settings', {'showMap': false});
      expect(store.read('future'), {'a': 1});
    });
  });

  group('Settings', () {
    test('the map toggle is saved', () async {
      final prefs = await prefsWith({});
      ProviderContainer make() => ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      final first = make();
      expect(first.read(settingsProvider).showMap, isFalse);
      first.read(settingsProvider.notifier).toggleMap();
      expect(first.read(settingsProvider).showMap, isTrue);
      first.dispose();

      final again = make();
      expect(again.read(settingsProvider).showMap, isTrue);
      again.dispose();
    });
  });
}
