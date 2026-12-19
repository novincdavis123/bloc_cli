import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/network/api_client.dart';
import '../../data/models/pet_models.dart';
import '../bloc/pet_bloc.dart';
import '../bloc/pet_event.dart';
import '../bloc/pet_state.dart';

/// Reusable State Connector Widget
/// Handles Loading, Error, and Initial states automatically so you only build the Loaded UI.
class PetStateConnector<T> extends StatelessWidget {
  final ApiClient? apiClient;
  final PetEvent? initialEvent;
  final Widget Function(BuildContext context, T data, PetBloc bloc) onLoaded;
  final Widget? emptyWidget;

  const PetStateConnector({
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
            ? PetBloc.fromClient(apiClient!)
            : sl.get<PetBloc>();
        if (initialEvent != null) bloc.add(initialEvent!);
        return bloc;
      },
      child: BlocConsumer<PetBloc, PetState>(
        listener: (context, state) {
          if (state is PetFailure) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error (${state.action}): ${state.message}'),
              ),
            );
          }
        },
        builder: (context, state) {
          final bloc = context.read<PetBloc>();
          return switch (state) {
            PetInitial() => emptyWidget ?? const Center(child: Text('Ready')),
            PetLoading() => const Center(child: CircularProgressIndicator()),
            PetFailure(:final message) => Center(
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
            PetSuccess<T>(:final data) => onLoaded(context, data, bloc),
            PetSuccess(:final data) =>
              data is T
                  ? onLoaded(context, data, bloc)
                  : const Center(child: Text('Completed')),
          };
        },
      ),
    );
  }
}

class PetPage extends StatelessWidget {
  final ApiClient? apiClient;
  const PetPage({super.key, this.apiClient});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pets')),
      body: PetStateConnector<List<Pet>>(
        apiClient: apiClient,
        initialEvent: const FindPetsByStatusEvent(status: ['available']),
        onLoaded: (context, pets, bloc) {
          return ListView.builder(
            itemCount: pets.length,
            itemBuilder: (context, index) {
              final pet = pets[index];
              return ListTile(
                title: Text(pet.name ?? 'Unnamed Pet'),
                subtitle: Text('ID: ${pet.id} • ${pet.status}'),
              );
            },
          );
        },
      ),
    );
  }
}
