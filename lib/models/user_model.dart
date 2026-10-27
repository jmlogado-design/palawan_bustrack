enum UserRole { passenger, driver, admin }

class AppUser {
  final String uid;
  final String username;
  final String displayName;
  final UserRole role;
  final int strikes;
  final String? phoneNumber;
  final String? email;

  AppUser({
    required this.uid,
    required this.username,
    required this.displayName,
    required this.role,
    this.strikes = 0,
    this.phoneNumber,
    this.email,
  });

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'username': username,
    'displayName': displayName,
    'role': role.name,
    'strikes': strikes,
    if (phoneNumber != null) 'phoneNumber': phoneNumber,
    if (email != null) 'email': email,
  };

  factory AppUser.fromMap(Map<String, dynamic> m) => AppUser(
    uid: m['uid'] ?? '',
    username: m['username'] ?? '',
    displayName: m['displayName'] ?? '',
    role: UserRole.values.firstWhere(
          (e) => e.name == m['role'],
      orElse: () => UserRole.passenger,
    ),
    strikes: m['strikes'] ?? 0,
    phoneNumber: m['phoneNumber'],
    email: m['email'],
  );
}