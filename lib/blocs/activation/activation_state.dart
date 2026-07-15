abstract class ActivationState {}

class ActivationStep1Initial extends ActivationState {} // Shows Email/Store form
class ActivationStep2Pending extends ActivationState {} // Shows Code form
class ActivationLoading extends ActivationState {}
class ActivationSuccess extends ActivationState {}

class ActivationFailed extends ActivationState {
  final String error;
  ActivationFailed(this.error);
}

class ActivationStep2HasCode extends ActivationState {
  final String email;
  ActivationStep2HasCode({required this.email});
}