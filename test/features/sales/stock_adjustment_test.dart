// Stock adjustment math + model shape tests.
//
// computeAdjustment is shared verbatim by the form preview and the
// transactional repository, so pinning it here pins preview == commit
// behaviour. Firestore transaction/rules behaviour itself needs the
// emulator suite.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';

void main() {
  group('computeAdjustment', () {
    test('increase adds the delta', () {
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.increase,
          entered: 5,
        ),
        (delta: 5, resulting: 25),
      );
    });

    test('decrease subtracts; cannot go below zero', () {
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.decrease,
          entered: 3,
        ),
        (delta: -3, resulting: 17),
      );
      expect(
        computeAdjustment(
          previousStock: 2,
          type: AdjustmentType.decrease,
          entered: 3,
        ),
        isNull,
      );
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.decrease,
          entered: 20,
        ),
        (delta: -20, resulting: 0),
      );
    });

    test('correction targets the counted quantity (spec example)', () {
      // Current 20, counted 17 -> delta -3, resulting 17.
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.correction,
          entered: 17,
        ),
        (delta: -3, resulting: 17),
      );
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.correction,
          entered: 25,
        ),
        (delta: 5, resulting: 25),
      );
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.correction,
          entered: 0,
        ),
        (delta: -20, resulting: 0),
      );
      // No-op correction is invalid (nothing to record).
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.correction,
          entered: 20,
        ),
        isNull,
      );
    });

    test('rejects non-positive deltas and negative counts', () {
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.increase,
          entered: 0,
        ),
        isNull,
      );
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.decrease,
          entered: 0,
        ),
        isNull,
      );
      expect(
        computeAdjustment(
          previousStock: 20,
          type: AdjustmentType.correction,
          entered: -1,
        ),
        isNull,
      );
    });
  });

  group('reason lists per type', () {
    test('increase offers opening/count/replacement/other', () {
      expect(
        AdjustmentReason.forType(AdjustmentType.increase),
        containsAll(<AdjustmentReason>[
          AdjustmentReason.openingStock,
          AdjustmentReason.physicalCount,
          AdjustmentReason.replacement,
          AdjustmentReason.other,
        ]),
      );
    });

    test('decrease offers damaged/lost/count/internal/other', () {
      expect(
        AdjustmentReason.forType(AdjustmentType.decrease),
        containsAll(<AdjustmentReason>[
          AdjustmentReason.damaged,
          AdjustmentReason.lost,
          AdjustmentReason.physicalCount,
          AdjustmentReason.internalUse,
          AdjustmentReason.other,
        ]),
      );
    });

    test('correction offers count/other only', () {
      expect(
        AdjustmentReason.forType(AdjustmentType.correction),
        <AdjustmentReason>[
          AdjustmentReason.physicalCount,
          AdjustmentReason.other,
        ],
      );
    });
  });

  group('InventoryMovement shapes (rules contract)', () {
    test('sale movement keeps the original 9-key shape', () {
      final InventoryMovement movement = InventoryMovement(
        id: 'mv-1',
        businessId: 'biz-1',
        productId: 'p1',
        saleId: 'sale-1',
        quantityDelta: -2,
        resultingStock: 43,
        reason: InventoryMovement.reasonSale,
        createdBy: 'owner-1',
      );
      final Map<String, dynamic> map = movement.toMap()
        ..['createdAt'] = FieldValue.serverTimestamp();
      expect(map.keys.toSet(), <String>{
        'id',
        'businessId',
        'productId',
        'saleId',
        'quantityDelta',
        'resultingStock',
        'reason',
        'createdBy',
        'createdAt',
      });
      expect(map['saleId'], 'sale-1');
    });

    test('adjustment movement writes the 14-key adjustment shape', () {
      final InventoryMovement movement = InventoryMovement(
        id: 'adj-1',
        businessId: 'biz-1',
        productId: 'p1',
        saleId: '',
        quantityDelta: -3,
        resultingStock: 17,
        reason: InventoryMovement.reasonAdjustment,
        createdBy: 'owner-1',
        previousStock: 20,
        adjustmentType: AdjustmentType.correction,
        reasonCode: AdjustmentReason.physicalCount,
        notes: 'Counted on shelf',
        reference: 'sheet-12',
      );
      final Map<String, dynamic> map = movement.toMap()
        ..['createdAt'] = FieldValue.serverTimestamp();
      expect(map.keys.toSet(), <String>{
        'id',
        'businessId',
        'productId',
        'saleId',
        'quantityDelta',
        'resultingStock',
        'reason',
        'createdBy',
        'createdAt',
        'previousStock',
        'adjustmentType',
        'reasonCode',
        'notes',
        'reference',
      });
      expect(map['saleId'], isNull);
      expect(map['adjustmentType'], 'correction');
      expect(map['reasonCode'], 'physical_count');
      expect(
        map['resultingStock'],
        (map['previousStock'] as int) + (map['quantityDelta'] as int),
      );
    });

    test('adjustment round-trips through fromMap', () {
      final InventoryMovement restored = InventoryMovement.fromMap(
        'adj-1',
        <String, dynamic>{
          'id': 'adj-1',
          'businessId': 'biz-1',
          'productId': 'p1',
          'saleId': null,
          'quantityDelta': 5,
          'resultingStock': 25,
          'reason': 'adjustment',
          'createdBy': 'owner-1',
          'previousStock': 20,
          'adjustmentType': 'increase',
          'reasonCode': 'opening_stock',
          'notes': null,
          'reference': null,
        },
      );
      expect(restored.isAdjustment, isTrue);
      expect(restored.adjustmentType, AdjustmentType.increase);
      expect(restored.reasonCode, AdjustmentReason.openingStock);
      expect(restored.previousStock, 20);
    });
  });
}
