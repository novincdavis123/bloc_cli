import '../../domain/repositories/pet_repository.dart';
import '../datasources/pet_remote_datasource.dart';
import '../models/pet_models.dart';

class PetRepositoryImpl implements PetRepository {
  final PetRemoteDataSource _remoteDataSource;
  PetRepositoryImpl(this._remoteDataSource);
    @override
  Future<dynamic> addPet({required Pet body}) {
    return _remoteDataSource.addPet(body: body);
  }

    @override
  Future<List<Pet>> findPetsByStatus({List<String>? status}) {
    return _remoteDataSource.findPetsByStatus(status: status);
  }

  // === END REPO IMPL ===
}
