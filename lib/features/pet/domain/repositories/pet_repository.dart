import '../../data/models/pet_models.dart';

abstract class PetRepository {
    Future<dynamic> addPet({required Pet body});

    Future<List<Pet>> findPetsByStatus({List<String>? status});

  // === END REPO INTERFACE ===
}
