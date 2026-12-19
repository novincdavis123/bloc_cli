// DOMAIN USECASES FOR FEATURE: Pet
import '../../data/models/pet_models.dart';
import '../repositories/pet_repository.dart';

class AddPetUseCase {
  final PetRepository _repository;
  const AddPetUseCase(this._repository);

  Future<dynamic> call({required Pet body}) async {
    final result = await _repository.addPet(body: body);
    return result;
  }
}

  class FindPetsByStatusUseCase {
  final PetRepository _repository;
  const FindPetsByStatusUseCase(this._repository);

  Future<List<Pet>> call({List<String>? status}) async {
    final result = await _repository.findPetsByStatus(status: status);
    return result;
  }
}

  // === END USECASES ===
