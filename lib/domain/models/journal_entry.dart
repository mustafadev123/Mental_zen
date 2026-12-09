class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.ciphertext,
    required this.nonce,
    required this.authenticationTag,
    required this.encryptionVersion,
    required this.tags,
    required this.localDate,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
  });

  final String id;
  final String ciphertext;
  final String nonce;
  final String authenticationTag;
  final int encryptionVersion;
  final List<String> tags;
  final String localDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
}
