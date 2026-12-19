import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_client.dart';
import '../../data/datasources/__feature___remote_datasource.dart';
import '../../data/repositories/__feature___repository_impl.dart';
import '../../domain/repositories/__feature___repository.dart';
import '../../domain/usecases/__feature___usecases.dart';
import '__feature___event.dart';
import '__feature___state.dart';

class __Feature__Bloc extends Bloc<__Feature__Event, __Feature__State> {
  // === END USECASE FIELDS ===

  __Feature__Bloc({
  // === END CTOR PARAMS ===
  })  :
  // === END CTOR INITS ===
        super(const __Feature__Initial()) {
  // === END EVENT REGISTRATIONS ===
  }

  factory __Feature__Bloc.fromRepository(__Feature__Repository repo) {
    return __Feature__Bloc(
  // === END FACTORY WIRING ===
    );
  }

  factory __Feature__Bloc.fromClient(ApiClient client) {
    final repo = __Feature__RepositoryImpl(__Feature__RemoteDataSourceImpl(client));
    return __Feature__Bloc.fromRepository(repo);
  }
  // === END EVENT HANDLERS ===
}
