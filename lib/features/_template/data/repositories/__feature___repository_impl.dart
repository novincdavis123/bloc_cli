import '../../domain/repositories/__feature___repository.dart';
import '../datasources/__feature___remote_datasource.dart';
import '../models/__feature___models.dart';

class __Feature__RepositoryImpl implements __Feature__Repository {
  final __Feature__RemoteDataSource _remoteDataSource;
  __Feature__RepositoryImpl(this._remoteDataSource);
  // === END REPO IMPL ===
}
