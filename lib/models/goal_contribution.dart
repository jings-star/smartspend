
class GoalContribution {
  final String id;
  final String goalId;
  final double amount;
  final DateTime contributedAt;

  const GoalContribution({
    required this.id,
    required this.goalId,
    required this.amount,
    required this.contributedAt,
  });
}
