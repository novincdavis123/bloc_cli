sealed class PetState {
  const PetState();
}

class PetInitial extends PetState {
  const PetInitial();
}

class PetLoading extends PetState {
  final String action;
  const PetLoading(this.action);
}

class PetSuccess<T> extends PetState {
  final String action;
  final T data;
  const PetSuccess({required this.action, required this.data});
}

class PetFailure extends PetState {
  final String action;
  final String message;
  const PetFailure({required this.action, required this.message});
}