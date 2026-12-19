import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_client.dart';
import '../../data/datasources/pet_remote_datasource.dart';
import '../../data/repositories/pet_repository_impl.dart';
import '../../domain/repositories/pet_repository.dart';
import '../../domain/usecases/pet_usecases.dart';
import 'pet_event.dart';
import 'pet_state.dart';
import '../../data/models/pet_models.dart';

class PetBloc extends Bloc<PetEvent, PetState> {
    final AddPetUseCase _addPetUseCase;

    final FindPetsByStatusUseCase _findPetsByStatusUseCase;

  // === END USECASE FIELDS ===

  PetBloc({
      required AddPetUseCase addPetUseCase,

      required FindPetsByStatusUseCase findPetsByStatusUseCase,

  // === END CTOR PARAMS ===
  })  :
          _addPetUseCase = addPetUseCase,

          _findPetsByStatusUseCase = findPetsByStatusUseCase,

  // === END CTOR INITS ===
        super(const PetInitial()) {
      on<AddPetEvent>(_onAddPet);

      on<FindPetsByStatusEvent>(_onFindPetsByStatus);

  // === END EVENT REGISTRATIONS ===
  }

  factory PetBloc.fromRepository(PetRepository repo) {
    return PetBloc(
        addPetUseCase: AddPetUseCase(repo),

        findPetsByStatusUseCase: FindPetsByStatusUseCase(repo),

  // === END FACTORY WIRING ===
    );
  }

  factory PetBloc.fromClient(ApiClient client) {
    final repo = PetRepositoryImpl(PetRemoteDataSourceImpl(client));
    return PetBloc.fromRepository(repo);
  }
    Future<void> _onAddPet(
    AddPetEvent event,
    Emitter<PetState> emit,
  ) async {
    emit(const PetLoading('addPet'));
    try {
      final result = await _addPetUseCase(body: event.body);
      emit(PetSuccess<dynamic>(action: 'addPet', data: result));
    } catch (e) {
      emit(PetFailure(action: 'addPet', message: e.toString()));
    }
  }

    Future<void> _onFindPetsByStatus(
    FindPetsByStatusEvent event,
    Emitter<PetState> emit,
  ) async {
    emit(const PetLoading('findPetsByStatus'));
    try {
      final result = await _findPetsByStatusUseCase(status: event.status);
      emit(PetSuccess<List<Pet>>(action: 'findPetsByStatus', data: result));
    } catch (e) {
      emit(PetFailure(action: 'findPetsByStatus', message: e.toString()));
    }
  }

  // === END EVENT HANDLERS ===
}
