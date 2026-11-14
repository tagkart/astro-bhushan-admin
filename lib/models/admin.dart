class Admin {
  final int id;
  final String name;
  final String email;

  const Admin({
    required this.id,
    required this.name,
    required this.email,
  });

  factory Admin.fromJson(Map<String, dynamic> j) => Admin(
        id: int.parse(j['id'].toString()),
        name: j['name'] as String,
        email: j['email'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};
}
