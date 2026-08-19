class MemberModel {
  final String id;
  final String name;
  final String userId;
  final bool isAdmin;

  MemberModel({
    required this.id,
    required this.name,
    required this.userId,
    this.isAdmin = false,
  });
}
