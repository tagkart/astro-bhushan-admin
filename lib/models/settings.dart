class AstrologerSettings {
  final bool astrologerOnline;
  final double chatRatePerMinute;
  final double callRatePerMinute;
  final String astrologerName;
  final String astrologerBio;
  final String astrologerSpecialties;
  final String? email;

  const AstrologerSettings({
    required this.astrologerOnline,
    required this.chatRatePerMinute,
    required this.callRatePerMinute,
    required this.astrologerName,
    required this.astrologerBio,
    required this.astrologerSpecialties,
    this.email,
  });

  factory AstrologerSettings.fromJson(Map<String, dynamic> j) =>
      AstrologerSettings(
        astrologerOnline: j['astrologer_online'] == true ||
            j['astrologer_online'].toString() == '1' ||
            j['astrologer_online'].toString() == 'true',
        chatRatePerMinute:
            double.tryParse(j['chat_rate_per_minute'].toString()) ?? 0.0,
        callRatePerMinute:
            double.tryParse(j['call_rate_per_minute'].toString()) ?? 0.0,
        astrologerName: j['astrologer_name'] as String? ?? '',
        astrologerBio: j['astrologer_bio'] as String? ?? '',
        astrologerSpecialties: j['astrologer_specialties'] as String? ?? '',
        email: j['email'] as String?,
      );

  AstrologerSettings copyWith({
    bool? astrologerOnline,
    double? chatRatePerMinute,
    double? callRatePerMinute,
  }) =>
      AstrologerSettings(
        astrologerOnline: astrologerOnline ?? this.astrologerOnline,
        chatRatePerMinute: chatRatePerMinute ?? this.chatRatePerMinute,
        callRatePerMinute: callRatePerMinute ?? this.callRatePerMinute,
        astrologerName: astrologerName,
        astrologerBio: astrologerBio,
        astrologerSpecialties: astrologerSpecialties,
        email: email,
      );
}
