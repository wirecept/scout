/// Defines a multi-step capability sequence.
///
/// Workflows group related capabilities into a named flow that AI systems
/// can use to guide users through complex operations.
///
/// ```dart
/// @Workflow(
///   id: 'fee_payment_workflow',
///   label: 'Pay Fees',
///   steps: [
///     WorkflowStep(order: 1, capabilityId: 'view_fee_structure'),
///     WorkflowStep(order: 2, capabilityId: 'view_fee_dues'),
///     WorkflowStep(order: 3, capabilityId: 'pay_fees_online'),
///     WorkflowStep(order: 4, capabilityId: 'download_fee_receipt'),
///   ],
/// )
/// class FeePaymentFlow {}
/// ```
class Workflow {
  final String id;
  final String label;
  final String? description;
  final List<WorkflowStep> steps;

  const Workflow({
    required this.id,
    required this.label,
    this.description,
    required this.steps,
  });
}

class WorkflowStep {
  final int order;
  final String capabilityId;
  final String? description;
  final bool optional;

  const WorkflowStep({
    required this.order,
    required this.capabilityId,
    this.description,
    this.optional = false,
  });
}
