import '../../../../core/network/api_client.dart';
import '../models/pet_models.dart';

abstract class PetRemoteDataSource {
    Future<dynamic> addPet({required Pet body});

    Future<List<Pet>> findPetsByStatus({List<String>? status});

  // === END INTERFACE ===
}

class PetRemoteDataSourceImpl implements PetRemoteDataSource {
  final ApiClient _client;
  PetRemoteDataSourceImpl(this._client);
    /// POST /pet
  @override
  Future<dynamic> addPet({required Pet body}) async {
    final res = await _client.request('POST', '/pet',
      body: body.toJson());
    return res;
  }

    /// GET /pet/findByStatus
  @override
  Future<List<Pet>> findPetsByStatus({List<String>? status}) async {
    final res = await _client.request('GET', '/pet/findByStatus',
      queryParams: {
        if (status != null) 'status': status,
      });
    return (res as List).map((e) => Pet.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  // === END IMPL ===
}
