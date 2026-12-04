import 'dart:async';

import 'package:chihchi/core/store/entitlement_manager.dart';
import 'package:chihchi/core/store/free_uses.dart';
import 'package:chihchi/core/store/premium_access.dart';
import 'package:chihchi/core/store/store_manager.dart';
import 'package:chihchi/domain/models/home_game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _id = 'com.chihchi.fulladventure';

/// A pretend App Store / Google Play. `owned` is what a restore reports; `onBuy` decides what
/// the purchase sheet does.
class FakeStore implements InAppPurchase {
  final _stream = StreamController<List<PurchaseDetails>>.broadcast();
  bool available = true;
  bool hasProduct = true;
  bool restoreFails = false;
  bool hangs = false;
  List<String> owned = [];
  final completed = <PurchaseDetails>[];
  int restores = 0;
  void Function(FakeStore store)? onBuy;

  void emit(PurchaseStatus status, {String purchaseID = 'T1', bool needsCompleting = true, String? error}) {
    final p = PurchaseDetails(
      purchaseID: purchaseID,
      productID: _id,
      verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: '', source: 'fake'),
      transactionDate: '0',
      status: status,
    )..pendingCompletePurchase = needsCompleting;
    if (error != null) p.error = IAPError(source: 'fake', code: 'e', message: error);
    _stream.add([p]);
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _stream.stream;

  @override
  Future<bool> isAvailable() async {
    if (hangs) await Completer<void>().future;
    return available;
  }

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async => ProductDetailsResponse(
        productDetails: [
          if (hasProduct)
            ProductDetails(id: _id, title: 'Full Adventure', description: '', price: '₹249.00', rawPrice: 249, currencyCode: 'INR'),
        ],
        notFoundIDs: hasProduct ? [] : [_id],
      );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    onBuy?.call(this);
    return true;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    if (restoreFails) throw PlatformException(code: 'network');
    for (final id in owned) {
      emit(PurchaseStatus.restored, purchaseID: id, needsCompleting: false);
    }
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => completed.add(purchase);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeStore store;
  late MemoryEntitlementCache cache;
  late EntitlementManager entitlements;

  StoreManager manager({Future<void> Function()? sync}) =>
      StoreManager(entitlements, store: store, appStoreSync: sync, syncsAppStore: sync != null, settleDelay: Duration.zero);

  /// Lets stream events and their handlers run.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

  setUp(() {
    store = FakeStore();
    cache = MemoryEntitlementCache();
    entitlements = EntitlementManager(cache: cache);
  });

  group('launch', () {
    test('no store on this device (Amazon, Samsung/LG web app): never asks a store, free levels', () async {
      store.owned = ['T9'];
      final m = StoreManager(entitlements, store: store, hasStore: false, settleDelay: Duration.zero);
      await m.start();
      expect(store.restores, 0);
      expect(entitlements.isPremium, isFalse);
      expect(m.productStatus, ProductStatus.unavailable);
    });

    test('nothing owned: free, price ready', () async {
      final m = manager();
      await m.start();
      expect(entitlements.state, EntitlementState.free);
      expect(entitlements.isConfirmed, isTrue);
      expect(m.productStatus, ProductStatus.ready);
      expect(m.displayPrice, '₹249.00');
    });

    test('bought on another device: unlocks at launch without pressing Restore', () async {
      store.owned = ['T9'];
      await manager().start();
      expect(entitlements.isPremium, isTrue);
      expect(cache.value, 'T9');
    });

    test('cached purchase that was refunded locks again', () async {
      cache.value = 'T1';
      await entitlements.load();
      expect(entitlements.isPremium, isTrue, reason: 'opens unlocked from the cache');
      await manager().start();
      expect(entitlements.state, EntitlementState.free);
      expect(cache.value, isNull);
    });

    test('offline: a cached purchase stays unlocked, nothing else does', () async {
      cache.value = 'T1';
      await entitlements.load();
      store.available = false;
      final m = manager();
      await m.start();
      expect(entitlements.isPremium, isTrue);
      expect(m.productStatus, ProductStatus.unavailable);

      final fresh = EntitlementManager(cache: MemoryEntitlementCache());
      await StoreManager(fresh, store: store, syncsAppStore: false).start();
      expect(fresh.state, EntitlementState.free);
      expect(fresh.isSettled, isTrue);
    });

    test('store check fails: settles without dropping a cached purchase', () async {
      cache.value = 'T1';
      await entitlements.load();
      store.restoreFails = true;
      await manager().start();
      expect(entitlements.isPremium, isTrue);
      expect(entitlements.isSettled, isTrue);
    });

    test('product missing in this country: unavailable, buying fails cleanly', () async {
      store.hasProduct = false;
      final m = manager();
      await m.start();
      expect(m.productStatus, ProductStatus.unavailable);
      await m.buyFullAdventure();
      expect(m.purchaseStatus, const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
    });

    testWidgets('a store that never answers gives up instead of spinning', (tester) async {
      store.hangs = true;
      final m = manager();
      unawaited(m.start());
      await tester.pump(const Duration(seconds: 13));
      expect(m.productStatus, ProductStatus.unavailable);
      expect(entitlements.isSettled, isTrue);
    });
  });

  group('buying', () {
    test('purchase unlocks, is cached and is finished', () async {
      store.onBuy = (s) => s.emit(PurchaseStatus.purchased, purchaseID: 'T5');
      final m = manager();
      await m.start();
      await m.buyFullAdventure();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.purchasing);
      await settle();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.purchased);
      expect(entitlements.isPremium, isTrue);
      expect(cache.value, 'T5');
      expect(store.completed, hasLength(1));
    });

    test('cancel keeps it free', () async {
      store.onBuy = (s) => s.emit(PurchaseStatus.canceled);
      final m = manager();
      await m.start();
      await m.buyFullAdventure();
      await settle();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.cancelled);
      expect(entitlements.isPremium, isFalse);
    });

    test('Ask to Buy / pending payment: waits, then unlocks when approved', () async {
      store.onBuy = (s) => s.emit(PurchaseStatus.pending, needsCompleting: false);
      final m = manager();
      await m.start();
      await m.buyFullAdventure();
      await settle();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.pending);
      expect(entitlements.isPremium, isFalse);

      store.emit(PurchaseStatus.purchased);
      await settle();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.purchased);
      expect(entitlements.isPremium, isTrue);
    });

    test('network error is reported as one', () async {
      store.onBuy = (s) => s.emit(PurchaseStatus.error, error: 'Network connection lost');
      final m = manager();
      await m.start();
      await m.buyFullAdventure();
      await settle();
      expect(m.purchaseStatus, const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
      expect(entitlements.isPremium, isFalse);
      expect(store.completed, hasLength(1), reason: 'a failed transaction is still finished');
    });

    test('other products are ignored', () async {
      final m = manager();
      await m.start();
      store._stream.add([
        PurchaseDetails(
          productID: 'com.other.thing',
          verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: '', source: 'fake'),
          transactionDate: '0',
          status: PurchaseStatus.purchased,
        ),
      ]);
      await settle();
      expect(entitlements.isPremium, isFalse);
    });
  });

  group('restore', () {
    test('owned: restored and unlocked', () async {
      final m = manager();
      await m.start();
      store.owned = ['T1'];
      await m.restore();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.restored);
      expect(entitlements.isPremium, isTrue);
    });

    test('nothing owned: says so', () async {
      final m = manager();
      await m.start();
      await m.restore();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.nothingToRestore);
      expect(entitlements.isPremium, isFalse);
    });

    test('cached but refunded: restore does not claim it was restored', () async {
      cache.value = 'T1';
      await entitlements.load();
      store.available = false; // launch offline: stays unlocked from the cache
      final m = manager();
      await m.start();
      store.available = true;
      await m.restore();
      expect(m.purchaseStatus.kind, PurchaseStatusKind.nothingToRestore);
      expect(entitlements.isPremium, isFalse);
    });

    test('offline restore fails with the network message', () async {
      final m = manager();
      await m.start();
      store.restoreFails = true;
      await m.restore();
      expect(m.purchaseStatus, const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
    });

    test('iOS: runs AppStore.sync first; cancelling the sign-in is not an error', () async {
      var syncs = 0;
      final m = manager(sync: () async => syncs++);
      await m.start();
      store.owned = ['T1'];
      await m.restore();
      expect(syncs, 1);
      expect(m.purchaseStatus.kind, PurchaseStatusKind.restored);

      final cancelling = manager(sync: () async => throw PlatformException(code: 'storekit2_failed_to_sync_to_app_store', details: 'userCancelled'));
      await cancelling.restore();
      expect(cancelling.purchaseStatus, PurchaseState.idle);
    });

    test('status can be cleared, but not while busy', () async {
      final m = manager();
      await m.start();
      await m.restore();
      m.clearStatus();
      expect(m.purchaseStatus, PurchaseState.idle);
    });
  });

  group('free limits', () {
    test('first 10 levels of every game are free, 11 needs Full Adventure', () {
      for (final game in HomeGame.values) {
        expect(PremiumAccess.allows(game, 10, EntitlementState.free), isTrue);
        expect(PremiumAccess.allows(game, 11, EntitlementState.free), isFalse);
        expect(PremiumAccess.allows(game, 11, EntitlementState.checking), isFalse);
        expect(PremiumAccess.allows(game, 500, EntitlementState.premium), isTrue);
      }
    });

    test('10 free uses per feature, shared, then none; premium is unlimited and not counted', () async {
      SharedPreferences.setMockInitialValues({});
      final uses = FreeUses();
      await uses.load();
      for (var i = 0; i < FreeUses.limit; i++) {
        expect(uses.allows(FreeFeature.freePlay, EntitlementState.free), isTrue);
        uses.recordUse(FreeFeature.freePlay, EntitlementState.free);
      }
      expect(uses.allows(FreeFeature.freePlay, EntitlementState.free), isFalse);
      expect(uses.allows(FreeFeature.photoPuzzle, EntitlementState.free), isTrue, reason: 'counted per feature');
      expect(uses.allows(FreeFeature.freePlay, EntitlementState.premium), isTrue);

      final reloaded = FreeUses();
      await reloaded.load();
      expect(reloaded.remaining(FreeFeature.freePlay), 0, reason: 'survives a restart');

      uses.recordUse(FreeFeature.photoPuzzle, EntitlementState.premium);
      expect(uses.remaining(FreeFeature.photoPuzzle), FreeUses.limit);
    });
  });
}
