/// Future-compatible entitlement abstraction for subscription tiers.
///
/// No billing, payments, or paywalls are active during the MVP.
/// Authoritative enforcement for future restricted capabilities (such as
/// original-quality download requests) belongs in server authorisation and
/// key-access design — never solely in UI button visibility.
library;

enum EntitlementTier {
  free('FREE'),
  premium('PREMIUM'),
  family('FAMILY');

  final String wireValue;
  const EntitlementTier(this.wireValue);
}

enum EntitlementFeature {
  sharedLibraries,
  uploadOriginal,
  downloadLowVariant,
  downloadRegularVariant,
  downloadOriginalVariant,
  priorityTransferQueue,
  advancedStorageTools,
}

abstract interface class EntitlementService {
  EntitlementTier get currentTier;
  bool canAccess(EntitlementFeature feature);
}

/// MVP default entitlement service (no billing active; all core MVP flows enabled).
class MvpEntitlementService implements EntitlementService {
  const MvpEntitlementService();

  @override
  EntitlementTier get currentTier => EntitlementTier.free;

  @override
  bool canAccess(EntitlementFeature feature) {
    // All MVP features are unlocked while payments/subscriptions are deferred.
    return true;
  }
}
