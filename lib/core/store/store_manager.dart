import 'dart:async';
import '../platform/app_platform.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

import 'entitlement_manager.dart';
import 'premium_access.dart';

enum ProductStatus {
  loading,
  ready,

  /// The store couldn't be reached, or the product isn't available in this country.
  unavailable,
}

enum PurchaseFailure { network, notVerified, other }

enum PurchaseStatusKind { idle, purchasing, pending, purchased, cancelled, restoring, restored, nothingToRestore, failed }

/// Where the purchase is in its journey. `failure` is set only for `failed`.
class PurchaseState {
  const PurchaseState(this.kind, [this.failure]);
  final PurchaseStatusKind kind;
  final PurchaseFailure? failure;

  static const idle = PurchaseState(PurchaseStatusKind.idle);

  @override
  bool operator ==(Object other) => other is PurchaseState && other.kind == kind && other.failure == failure;
  @override
  int get hashCode => Object.hash(kind, failure);
}

/// Talks to the App Store / Google Play: loads the product and its local price, buys, restores,
/// and listens for purchases that arrive later (Ask to Buy approvals, purchases on another
/// device, refunds). What is unlocked is decided by `EntitlementManager`.
class StoreManager extends ChangeNotifier {
  StoreManager(
    this.entitlements, {
    InAppPurchase? store,
    Future<void> Function()? appStoreSync,
    bool? syncsAppStore,
    bool? hasStore,
    this.settleDelay = const Duration(seconds: 2),
  })  : _storeOverride = store,
        _hasStore = hasStore ?? !AppPlatform.isWeb,
        _appStoreSync = (syncsAppStore ?? AppPlatform.isIOS) ? (appStoreSync ?? _syncAppStore) : null;

  final EntitlementManager entitlements;
  final InAppPurchase? _storeOverride;

  /// False where the device has no App Store / Google Play to buy from: the web app (Samsung/LG
  /// TVs) and Amazon devices. Those never contact a store and keep the free levels.
  final bool _hasStore;

  /// iOS only: AppStore.sync(), which the Restore button runs first (it may ask for the Apple
  /// Account password), like the Swift app.
  final Future<void> Function()? _appStoreSync;

  /// How long purchases reported by a restore are given to arrive through the stream.
  final Duration settleDelay;

  static Future<void> _syncAppStore() =>
      InAppPurchase.instance.getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>().sync();
  InAppPurchase get _store => _storeOverride ?? InAppPurchase.instance;

  ProductStatus productStatus = ProductStatus.loading;
  PurchaseState purchaseStatus = PurchaseState.idle;
  ProductDetails? fullAdventure;

  StreamSubscription<List<PurchaseDetails>>? _updates;
  final Set<String> _owned = {};

  /// The local price exactly as the store gives it (for example "$2.99").
  String? get displayPrice => fullAdventure?.price;

  void _set(PurchaseState state) {
    purchaseStatus = state;
    notifyListeners();
  }

  /// Starts listening for purchases and checks what is owned. Call once at launch.
  Future<void> start() async {
    // No store here (Samsung/LG TV web app, Amazon devices): free levels only.
    if (!_hasStore) {
      productStatus = ProductStatus.unavailable;
      entitlements.settleWithoutAnswer();
      notifyListeners();
      return;
    }
    try {
      _updates ??= _store.purchaseStream.listen(_handle, onError: (_) {});
      // A store that never answers (no Google account, no network) must not leave the price
      // spinning: every call gives up after a while and the page says it is unavailable.
      if (!await _store.isAvailable().timeout(_wait, onTimeout: () => false)) {
        productStatus = ProductStatus.unavailable;
        entitlements.settleWithoutAnswer();
        notifyListeners();
        return;
      }
      // Both stores answer this quietly from the device's own record (Google Play's purchase
      // cache; StoreKit 2's Transaction.currentEntitlements, which works offline and never asks
      // for a password). So a purchase made on another device unlocks this one, and a refunded
      // one locks again, without the Restore button.
      try {
        await _queryOwned();
      } catch (_) {
        entitlements.settleWithoutAnswer();
      }
      await loadProducts();
    } catch (_) {
      productStatus = ProductStatus.unavailable;
      entitlements.settleWithoutAnswer();
      notifyListeners();
    }
  }

  static const _wait = Duration(seconds: 12);

  Future<void> _queryOwned() async {
    _owned.clear();
    await _store.restorePurchases().timeout(_wait);
    // Restored purchases arrive through the stream; give them a moment.
    await Future<void>.delayed(settleDelay);
    await entitlements.storeAnswered(_owned.toList());
  }

  Future<void> loadProducts() async {
    productStatus = ProductStatus.loading;
    notifyListeners();
    try {
      final response = await _store.queryProductDetails(PremiumProduct.allIDs).timeout(_wait);
      fullAdventure = response.productDetails
          .where((p) => p.id == PremiumProduct.fullAdventure.id)
          .cast<ProductDetails?>()
          .firstWhere((_) => true, orElse: () => null);
      productStatus = fullAdventure == null ? ProductStatus.unavailable : ProductStatus.ready;
    } catch (_) {
      productStatus = ProductStatus.unavailable;
    }
    notifyListeners();
  }

  Future<void> buyFullAdventure() async {
    if (fullAdventure == null) await loadProducts();
    final product = fullAdventure;
    if (product == null) {
      _set(const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
      return;
    }
    _set(const PurchaseState(PurchaseStatusKind.purchasing));
    try {
      final started = await _store.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
      if (!started) _set(const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.other));
    } catch (_) {
      _set(const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.other));
    }
  }

  /// Asks the store for this account's purchases (needs the internet).
  Future<void> restore() async {
    _set(const PurchaseState(PurchaseStatusKind.restoring));
    try {
      // No timeout here: the Apple Account sign-in sheet may be up.
      await _appStoreSync?.call();
    } on PlatformException catch (e) {
      final cancelled = '${e.details}'.contains('userCancelled');
      _set(cancelled ? PurchaseState.idle : const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
      return;
    } catch (_) {
      _set(const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
      return;
    }
    try {
      // The store's answer is complete on both platforms: nothing owned means a cached purchase
      // was refunded, so it locks again (as in the Swift app).
      await _queryOwned();
      _set(PurchaseState(entitlements.isPremium ? PurchaseStatusKind.restored : PurchaseStatusKind.nothingToRestore));
    } catch (_) {
      _set(const PurchaseState(PurchaseStatusKind.failed, PurchaseFailure.network));
    }
  }

  void clearStatus() {
    if (purchaseStatus.kind != PurchaseStatusKind.purchasing && purchaseStatus.kind != PurchaseStatusKind.restoring) {
      _set(PurchaseState.idle);
    }
  }

  Future<void> _handle(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (PremiumProduct.fromID(purchase.productID) == null) continue;
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _set(const PurchaseState(PurchaseStatusKind.pending));
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final id = purchase.purchaseID ?? purchase.productID;
          _owned.add(id);
          await entitlements.storeAnswered([id]);
          if (purchase.status == PurchaseStatus.purchased) {
            _set(const PurchaseState(PurchaseStatusKind.purchased));
          } else if (purchaseStatus.kind == PurchaseStatusKind.pending) {
            _set(const PurchaseState(PurchaseStatusKind.purchased));
          }
        case PurchaseStatus.canceled:
          _set(const PurchaseState(PurchaseStatusKind.cancelled));
        case PurchaseStatus.error:
          final message = purchase.error?.message.toLowerCase() ?? '';
          _set(PurchaseState(PurchaseStatusKind.failed,
              message.contains('network') ? PurchaseFailure.network : PurchaseFailure.other));
      }
      if (purchase.pendingCompletePurchase) {
        try {
          await _store.completePurchase(purchase);
        } catch (_) {}
      }
    }
  }

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }
}
