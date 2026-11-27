import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:quickmath_kids/widgets/top_snack_bar.dart';

final billingServiceProvider = ChangeNotifierProvider<BillingService>((ref) {
  final billingService = BillingService();
  billingService.initialize();
  ref.onDispose(() => billingService.dispose());
  return billingService;
});

class BillingService extends ChangeNotifier {
  static const String _premiumProductId = 'premium_plan';
  static const String _premiumKey = 'is_premium';
  static const String _resetKey = 'is_reset';
  static final BillingService _instance = BillingService._internal();
  final InAppPurchase _iap = InAppPurchase.instance;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _isPremium = false;
  bool _isInitialized = false;
  bool _isReset = false;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Completer<PurchaseStatus>? _purchaseResult;

  factory BillingService() => _instance;

  BillingService._internal();

  bool get isPremium => _isPremium;
  bool get isInitialized => _isInitialized;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // 1. Load cached status immediately (FAST)
      await _loadCachedStatus();
    } catch (e) {
      debugPrint('BillingService: Error loading cached status: $e');
      _isPremium = false;
    } finally {
      _isInitialized = true;
      notifyListeners();
    }

    // 2. Perform network checks in background (SLOW)
    _performBackgroundVerification();
  }

  Future<void> grantPromoPremium() async {
    _isPremium = true;
    _isReset = false;
    await _storage.write(key: _premiumKey, value: 'true');
    await _storage.write(key: _resetKey, value: 'false');
    debugPrint('BillingService: Premium granted via promo code');
    notifyListeners();
  }

  Future<void> _performBackgroundVerification() async {
    final bool available;
    try {
      available = await _iap.isAvailable();
    } catch (e) {
      debugPrint('BillingService: Error checking billing availability: $e');
      return;
    }

    if (!available) {
      debugPrint(
          'BillingService: In-app purchase not available on this device');
      return;
    }

    _subscription = _iap.purchaseStream.listen(
      _handlePurchaseUpdates,
      onDone: () {
        debugPrint('BillingService: Purchase stream done');
        _subscription?.cancel();
      },
      onError: (error) {
        debugPrint('BillingService: Purchase stream error: $error');
      },
    );

    // Check the store at every launch so the cached flag can't outlive the
    // purchase. On iOS this matters because the Keychain survives uninstall
    // (B6). With StoreKit 2 (iOS 15+) restorePurchases only reads
    // Transaction.currentEntitlements: no Apple ID prompt, works offline.
    await _verifyPurchaseStatus();
  }

  Future<void> _loadCachedStatus() async {
    final results = await Future.wait([
      _storage.read(key: _premiumKey),
      _storage.read(key: _resetKey),
    ]);
    String? localPremium = results[0];
    String? localReset = results[1];

    _isReset = localReset == 'true';

    if (_isReset) {
      _isPremium = false;
    } else {
      _isPremium = localPremium == 'true';
    }
    debugPrint('BillingService: Loaded cached premium status: $_isPremium');
  }

  Future<void> _verifyPurchaseStatus() async {
    String? localReset = await _storage.read(key: _resetKey);
    bool isReset = localReset == 'true';

    if (isReset) {
      _isPremium = false;
      await _storage.write(key: _premiumKey, value: 'false');
      await _storage.write(key: _resetKey, value: 'false');
      debugPrint('BillingService: Reset applied, premium revoked');
      notifyListeners();
      return;
    }

    bool isPurchased = false;
    final Completer<bool> completer = Completer<bool>();

    StreamSubscription<List<PurchaseDetails>>? tempSubscription;
    tempSubscription = _iap.purchaseStream.listen(
      (List<PurchaseDetails> purchaseDetailsList) {
        debugPrint(
            'BillingService: Received purchase details during verify: $purchaseDetailsList');
        for (var purchase in purchaseDetailsList) {
          if (purchase.productID == _premiumProductId) {
            if (purchase.status == PurchaseStatus.purchased ||
                purchase.status == PurchaseStatus.restored) {
              isPurchased = true;

              // CRITICAL FIX: Ensure redeemed codes are acknowledged
              _completePurchase(purchase);

              if (!completer.isCompleted) completer.complete(true);
            } else if (purchase.status == PurchaseStatus.error) {
              debugPrint('BillingService: Purchase error: ${purchase.error}');
              if (!completer.isCompleted) completer.complete(false);
            }
          }
        }
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(false);
      },
      onError: (error) {
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    try {
      await _iap.restorePurchases();
    } catch (e) {
      debugPrint('BillingService: Error triggering restore purchases: $e');
      if (!completer.isCompleted) completer.complete(false);
    }

    await completer.future.timeout(const Duration(seconds: 15), onTimeout: () {
      debugPrint('BillingService: Restore purchases timed out');
      return false;
    }).catchError((e) => false);

    await tempSubscription.cancel();

    if (isPurchased) {
      await _storage.write(key: _premiumKey, value: 'true');
      await _storage.write(key: _resetKey, value: 'false');
      _isPremium = true;
      _isReset = false;
      debugPrint('BillingService: Premium status confirmed');
    } else {
      await _storage.write(key: _premiumKey, value: 'false');
      _isPremium = false;
      debugPrint('BillingService: No premium purchase found');
    }
    notifyListeners();
  }

  Future<bool> purchasePremium(BuildContext context) async {
    final bool available = await _iap.isAvailable();
    if (!available) {
      _showSnackBar(context, 'In-app purchases are not available.');
      return false;
    }

    final ProductDetailsResponse response =
        await _iap.queryProductDetails({_premiumProductId});
    if (response.error != null || response.productDetails.isEmpty) {
      _showSnackBar(context, 'Product not found. Please try again later.');
      return false;
    }

    final ProductDetails product = response.productDetails.first;
    final PurchaseParam purchaseParam = PurchaseParam(productDetails: product);

    _purchaseResult = Completer<PurchaseStatus>();
    try {
      await _iap.buyNonConsumable(purchaseParam: purchaseParam);
      // buyNonConsumable only starts the flow; the outcome arrives on the stream.
      final status = await _purchaseResult!.future;
      if (!context.mounted) return status == PurchaseStatus.purchased;
      if (status == PurchaseStatus.pending) {
        _showSnackBar(context, 'Purchase is pending approval.');
      } else if (status == PurchaseStatus.error) {
        _showSnackBar(context, 'Purchase failed. Please try again.');
      }
      return status == PurchaseStatus.purchased ||
          status == PurchaseStatus.restored;
    } catch (e) {
      if (e.toString().contains('itemAlreadyOwned')) {
        await grantPromoPremium();
        _showSnackBar(context, 'You already own Premium! Access granted.');
        return true;
      }
      if (context.mounted) {
        _showSnackBar(context, 'Failed to initiate purchase.');
      }
      return false;
    } finally {
      _purchaseResult = null;
    }
  }

  Future<bool> restorePurchase() async {
    _isReset = false;
    await _storage.write(key: _resetKey, value: 'false');
    await _verifyPurchaseStatus();
    notifyListeners();
    return _isPremium;
  }

  Future<void> resetPremium() async {
    _isPremium = false;
    _isReset = true;
    await _storage.write(key: _premiumKey, value: 'false');
    await _storage.write(key: _resetKey, value: 'true');
    debugPrint('BillingService: Premium access reset locally');
    notifyListeners();
  }

  void _handlePurchaseUpdates(List<PurchaseDetails> purchaseDetailsList) {
    for (var purchase in purchaseDetailsList) {
      if (purchase.productID == _premiumProductId) {
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            _isPremium = true;
            _isReset = false;
            _storage.write(key: _premiumKey, value: 'true');
            _storage.write(key: _resetKey, value: 'false');

            // CRITICAL: Acknowledge purchase so Play Store knows redemption is finished
            _completePurchase(purchase);
            debugPrint(
                'BillingService: Premium purchased/restored successfully');
            notifyListeners();
            _finishPurchaseFlow(purchase.status);
            break;
          case PurchaseStatus.pending:
            debugPrint('BillingService: Purchase pending');
            _finishPurchaseFlow(purchase.status);
            break;
          case PurchaseStatus.error:
          case PurchaseStatus.canceled:
            debugPrint(
                'BillingService: Purchase ${purchase.status.name}: ${purchase.error}');
            // Apple expects failed/cancelled transactions to be finished too.
            _completePurchase(purchase);
            _finishPurchaseFlow(purchase.status);
            break;
        }
      }
    }
  }

  // completePurchase can throw synchronously: in_app_purchase_storekit's StoreKit 2
  // path null-checks purchaseID, which is null for transaction id 0 (the first
  // Xcode-local test transaction). An escaped error skipped _finishPurchaseFlow and
  // left the purchase spinner hanging, so log it instead.
  void _completePurchase(PurchaseDetails purchase) {
    if (!purchase.pendingCompletePurchase) return;
    Future.sync(() => _iap.completePurchase(purchase)).catchError((Object e) {
      debugPrint('BillingService: completePurchase failed: $e');
    });
  }

  void _finishPurchaseFlow(PurchaseStatus status) {
    final result = _purchaseResult;
    if (result != null && !result.isCompleted) result.complete(status);
  }

  void _showSnackBar(BuildContext context, String message) {
    showTopSnackBar(context, SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
