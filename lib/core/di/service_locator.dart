// CENTRAL DEPENDENCY INJECTION CONTAINER (PURE DART)
import '../network/api_client.dart';


  
  import '../../features/pet/data/datasources/pet_remote_datasource.dart';
import '../../features/pet/data/repositories/pet_repository_impl.dart';
import '../../features/pet/domain/repositories/pet_repository.dart';
import '../../features/pet/presentation/bloc/pet_bloc.dart';

  // === END DI IMPORTS ===

class ServiceLocator {
  ServiceLocator._();
  static final ServiceLocator instance = ServiceLocator._();

  final Map<Type, dynamic> _singletons = {};
  final Map<Type, dynamic Function()> _factories = {};

  void registerSingleton<T>(T instance) => _singletons[T] = instance;
  void registerFactory<T>(T Function() factory) => _factories[T] = factory;

  T get<T>() {
    if (_singletons.containsKey(T)) return _singletons[T] as T;
    if (_factories.containsKey(T)) return _factories[T]!() as T;
    throw StateError('Service of type $T is not registered in ServiceLocator.');
  }

  /// Initialize core services and all generated feature dependencies
  void init({String? bearerToken}) {
    final apiClient = ApiClient(bearerToken: bearerToken);
    registerSingleton<ApiClient>(apiClient);

      // Pet Feature DI
    registerSingleton<PetRemoteDataSource>(PetRemoteDataSourceImpl(apiClient));
    registerSingleton<PetRepository>(PetRepositoryImpl(get<PetRemoteDataSource>()));
    registerFactory<PetBloc>(() => PetBloc.fromRepository(get<PetRepository>()));

  // === END FEATURE REGISTRATIONS ===
  }
}

final sl = ServiceLocator.instance;
