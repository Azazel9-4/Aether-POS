abstract class ActivationEvent {}

class CheckActivationStatus extends ActivationEvent {}

// NEW: Step 1 Event
class SubmitActivationRequest extends ActivationEvent {
  final String email;
  final String storeName;
  SubmitActivationRequest(this.email, this.storeName);
}

// UPDATED: Step 2 Event
class SubmitActivationCode extends ActivationEvent {
  final String code;
  final String email;
  SubmitActivationCode(this.code, this.email);
}

// NEW: In case user wants to go back to Step 1
class ResetToStep1 extends ActivationEvent {}