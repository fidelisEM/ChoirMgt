/// A payment's `type` ('monthly', 'quarterly', 'annual', 'special',
/// 'registration', or anything else), in the person's language, reusing the
/// same words "My contributions" already shows a member.
String paymentTypeLabel(String type, String Function(String) t) {
  switch (type) {
    case 'monthly':
      return t('portalTypeMonthly');
    case 'registration':
      return t('portalTypeRegistration');
    case 'quarterly':
      return t('portalTypeQuarterly');
    case 'annual':
      return t('portalTypeAnnual');
    case 'special':
      return t('portalTypeSpecial');
    default:
      return t('portalTypeOther');
  }
}
