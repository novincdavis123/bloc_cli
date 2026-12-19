sealed class __Feature__State {
  const __Feature__State();
}

class __Feature__Initial extends __Feature__State {
  const __Feature__Initial();
}

class __Feature__Loading extends __Feature__State {
  final String action;
  const __Feature__Loading(this.action);
}

class __Feature__Success<T> extends __Feature__State {
  final String action;
  final T data;
  const __Feature__Success({required this.action, required this.data});
}

class __Feature__Failure extends __Feature__State {
  final String action;
  final String message;
  const __Feature__Failure({required this.action, required this.message});
}