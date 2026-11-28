class Household {
  Household({required this.id, required this.name, required this.joinCode});
  final String id;
  final String name;
  final String joinCode;

  factory Household.fromRow(Map<String, dynamic> r) => Household(
        id: r['id'] as String,
        name: r['name'] as String,
        joinCode: (r['join_code'] ?? '') as String,
      );
}

class Member {
  Member({required this.userId, required this.role, required this.label, required this.index});
  final String userId;
  final String role;

  /// "You" for the signed-in user, "Flatmate 2", "Flatmate 3"… for the others.
  /// The backend keeps no names or emails for other members (auth tables stay private).
  final String label;
  final int index;
}

class Balance {
  Balance({required this.member, required this.cents});
  final Member member;

  /// Positive: the household owes this member. Negative: they owe the household.
  final int cents;
}

class Bill {
  Bill({
    required this.id,
    required this.title,
    required this.amountCents,
    required this.paidBy,
    required this.createdAt,
    this.note,
  });
  final String id;
  final String title;
  final int amountCents;
  final String paidBy;
  final DateTime createdAt;
  final String? note;

  factory Bill.fromRow(Map<String, dynamic> r) => Bill(
        id: r['id'] as String,
        title: r['title'] as String,
        amountCents: asInt(r['amount_cents']),
        paidBy: r['paid_by'] as String,
        createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
        note: r['note'] as String?,
      );
}

/// Postgres bigint arrives as a JSON string from the data API; ints/doubles as numbers.
int asInt(Object? v) => v is num ? v.toInt() : int.parse('$v');
