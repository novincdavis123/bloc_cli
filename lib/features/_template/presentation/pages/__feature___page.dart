import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_client.dart';
import '../../data/models/__feature___models.dart';
import '../bloc/__feature___bloc.dart';
import '../bloc/__feature___event.dart';
import '../bloc/__feature___state.dart';

/// Reusable State Connector Widget
/// Handles Loading, Error, and Initial states automatically so you only build the Loaded UI.
class __Feature__StateConnector<T> extends StatelessWidget {
  final ApiClient? apiClient;
  final __Feature__Event? initialEvent;
  final Widget Function(BuildContext context, T data, __Feature__Bloc bloc)
  onLoaded;
  final Widget? emptyWidget;

  const __Feature__StateConnector({
    super.key,
    required this.onLoaded,
    this.apiClient,
    this.initialEvent,
    this.emptyWidget,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final bloc = apiClient != null
            ? __Feature__Bloc.fromClient(apiClient!)
            : sl.get<__Feature__Bloc>();
        if (initialEvent != null) bloc.add(initialEvent!);
        return bloc;
      },
      child: BlocConsumer<__Feature__Bloc, __Feature__State>(
        listener: (context, state) {
          if (state is __Feature__Failure) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error (${state.action}): ${state.message}'),
              ),
            );
          }
        },
        builder: (context, state) {
          final bloc = context.read<__Feature__Bloc>();
          return switch (state) {
            __Feature__Initial() =>
              emptyWidget ?? const Center(child: Text('Ready')),
            __Feature__Loading() => const Center(
              child: CircularProgressIndicator(),
            ),
            __Feature__Failure(:final message) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message, textAlign: TextAlign.center),
                  if (initialEvent != null)
                    ElevatedButton(
                      onPressed: () => bloc.add(initialEvent!),
                      child: const Text('Retry'),
                    ),
                ],
              ),
            ),
            __Feature__Success<T>(:final data) => onLoaded(context, data, bloc),
            __Feature__Success(:final data) =>
              data is T
                  ? onLoaded(context, data as T, bloc)
                  : const Center(child: Text('Completed')),
          };
        },
      ),
    );
  }
}

class __Feature__Page extends StatelessWidget {
  final ApiClient? apiClient;
  const __Feature__Page({super.key, this.apiClient});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('__Feature__')),
      body: __Feature__StateConnector<dynamic>(
        apiClient: apiClient,
        onLoaded: (context, data, bloc) {
          return Center(child: Text('Loaded: $data'));
        },
      ),
    );
  }
}
