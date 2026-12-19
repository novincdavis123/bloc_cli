import '../../data/models/pet_models.dart';

sealed class PetEvent {
  const PetEvent();
}
  class AddPetEvent extends PetEvent {
  final Pet body;

  const AddPetEvent({required this.body});
}

  class FindPetsByStatusEvent extends PetEvent {
  final List<String>? status;

  const FindPetsByStatusEvent({this.status});
}

  // === END EVENTS ===
