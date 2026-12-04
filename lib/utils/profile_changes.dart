/// What a profile save should actually change.
///
/// The email is special: it is the person's login. Changing it asks the login
/// system to send a confirmation, and the address only takes effect once it is
/// confirmed, so it is never written to the profile here, and it is only asked
/// for when it really is different from the current one.
class ProfileChanges {
  const ProfileChanges({required this.fields, this.newEmail});

  /// Columns to write to the profile row.
  final Map<String, dynamic> fields;

  /// The address to ask the login system to move to, or null when the email
  /// is unchanged (or was not given).
  final String? newEmail;

  bool get isEmpty => fields.isEmpty && newEmail == null;
}

ProfileChanges profileChanges({
  required String? currentEmail,
  String? displayName,
  String? phoneNumber,
  String? profileImageUrl,
  String? email,
}) {
  final fields = <String, dynamic>{};
  if (displayName != null) fields['full_name'] = displayName.trim();
  if (phoneNumber != null) fields['phone_number'] = phoneNumber.trim();
  if (profileImageUrl != null) fields['profile_image_url'] = profileImageUrl;

  final wanted = email?.trim() ?? '';
  final same =
      wanted.toLowerCase() == (currentEmail ?? '').trim().toLowerCase();
  return ProfileChanges(
    fields: fields,
    newEmail: wanted.isEmpty || same ? null : wanted,
  );
}
