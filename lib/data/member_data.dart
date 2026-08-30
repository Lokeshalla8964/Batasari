import '../models/member_model.dart';
import '../services/auth_service.dart';

/// Members of a group.
///
/// Was a hardcoded single member called "Loki" with the invented id
/// "TC100005", shown to every user in every group. Now it starts with
/// the real signed-in user as the group's admin, and fills in as real
/// members are added.
List<MemberModel> get groupMembers => [
  MemberModel(
    id: AuthService.user?.id ?? "me",
    name: AuthService.displayName,
    userId: AuthService.shortUserId,
    isAdmin: true,
  ),
];
