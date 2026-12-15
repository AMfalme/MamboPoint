import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/utils/search_tokens.dart';

void main() {
  group('buildNameTokens', () {
    test('produces lowercase prefixes from two characters upwards', () {
      final List<String> tokens = buildNameTokens('Tomatoes');
      expect(tokens, contains('to'));
      expect(tokens, contains('tom'));
      expect(tokens, contains('tomatoes'));
      expect(tokens, isNot(contains('t')));
    });

    test('tokenises every word and is deterministic', () {
      final List<String> tokens = buildNameTokens('Fresh Tomatoes');
      expect(tokens, contains('fre'));
      expect(tokens, contains('tom'));
      expect(tokens.first, 'fr');
      expect(tokens, equals(buildNameTokens('Fresh Tomatoes')));
    });

    test('ignores punctuation and casing', () {
      expect(
        buildNameTokens('Tomato-2kg'),
        equals(buildNameTokens('tomato 2kg')),
      );
    });

    test('caps the number of tokens', () {
      final List<String> tokens = buildNameTokens(
        'a very long product name indeed',
        maxTokens: 5,
      );
      expect(tokens.length, 5);
    });

    test('keeps single character words', () {
      expect(buildNameTokens('a'), equals(<String>['a']));
    });

    test('returns empty for blank names', () {
      expect(buildNameTokens('   '), isEmpty);
    });

    test('returns empty when maxTokens is not positive', () {
      expect(buildNameTokens('Tomatoes', maxTokens: 0), isEmpty);
    });
  });

  group('normalisation helpers', () {
    // firestore.rules `isValidProduct` requires
    // `skuLower == sku.lower()` and `nameLower == name.lower()` EXACTLY
    // (internal whitespace preserved). The helpers must therefore be a
    // plain lowercase; whitespace-stripped keys are only for index doc
    // ids (via `uniqueKey`), never for the persisted fields.
    test('normalizeSku is exactly lowercase (rules contract)', () {
      expect(normalizeSku('TOM-001'), 'tom-001');
      expect(normalizeSku('ABC 123'), 'abc 123'); // internal space kept
      expect(normalizeSku('AbC  XyZ'), 'abc  xyZ'.toLowerCase());
    });

    test('normalizeBarcode strips whitespace', () {
      expect(normalizeBarcode(' 616110 123456 '), '616110123456');
    });

    test('normalizeName is exactly lowercase (rules contract)', () {
      // No trimming here: callsites supply trimmed names, and the rules
      // compare against `name.lower()` verbatim.
      expect(normalizeName('Fresh Tomatoes'), 'fresh tomatoes');
    });
  });
}
