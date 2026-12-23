import '../entities/active_connection.dart';
import '../repositories/connection_repository.dart';

class WatchUnexpectedExit {
  const WatchUnexpectedExit(this._repo);
  final ConnectionRepository _repo;

  Stream<int> call() => _repo.watchUnexpectedExit();
}

class CheckConnectivity {
  const CheckConnectivity(this._repo);
  final ConnectionRepository _repo;

  Future<bool> call() => _repo.checkConnectivity();
}

class ReapplySystemProxy {
  const ReapplySystemProxy(this._repo);
  final ConnectionRepository _repo;

  Future<void> call() => _repo.reapplySystemProxy();
}

class GetActiveConnections {
  const GetActiveConnections(this._repo);
  final ConnectionRepository _repo;

  Future<List<ActiveConnection>> call() => _repo.getActiveConnections();
}
