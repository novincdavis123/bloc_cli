## Flutter Clean Architecture + BLoC Boilerplate




A production-ready Flutter boilerplate implementing Clean Architecture, BLoC with Sealed States, Pure-Dart Dependency Injection, and an Automated Swagger/OpenAPI Feature Generator.
Instead of writing repetitive networking, serialization, and state management boilerplate for every new feature, developers generate complete, type-safe feature modules directly from the backend Swagger specification and focus strictly on business rules and UI.

Table of Contents

• Key Features
• Architecture Overview
• Prerequisites
• Getting Started
• Feature & API Code Generation
• Project Structure
• Layer Responsibilities
• Usage Examples
• Development Guidelines
• Troubleshooting

Key Features

• Zero-Dependency Pure-Dart Codegen: Generates full Clean Architecture modules directly from live Swagger/OpenAPI JSON specs using dart:io (no Java, Node.js, or build_runner required).
• Non-Destructive Incremental Updates: Adds new endpoints to existing features via // === END ... === markers without overwriting custom UI or business logic.
• Edge Sanitization & Null Safety: Strips null query parameters, sanitizes reserved keywords, and maps JSON responses into strongly typed, null-safe models at the network boundary.
• Exhaustive Sealed States: Uses Dart 3 sealed class hierarchies (Initial, Loading, Success<T>, Failure) for compile-time state safety.
• Plug-and-Play UI Connector: Provides <Feature>StateConnector<T> to handle BlocProvider, loading indicators, and error snackbars automatically—exposing a clean onLoaded builder for UI widgets.
• Auto-Wired DI & Routing: Automatically registers every generated feature into ServiceLocator and AppRouter.

Architecture Overview

Data flows strictly inward from the network edge to the UI:
text
[Swagger JSON]
      │
      ▼ (create_bloc_feature.dart)
┌─────────────────────────────────────────────────────────────────────┐
│ DATA LAYER          RemoteDataSource ──▶ Models (Edge Sanitization) │
│                            │                                        │
│                     RepositoryImpl (Data Plumbing & Caching)        │
├────────────────────────────┼────────────────────────────────────────┤
│ DOMAIN LAYER               ▼                                        │
│                     Repository (Abstract Contract)                  │
│                            │                                        │
│                     UseCases (Custom Business Rules & Validation)   │
├────────────────────────────┼────────────────────────────────────────┤
│ PRESENTATION LAYER         ▼                                        │
│                     BLoC (Sealed Events & States)                   │
│                            │                                        │
│                     StateConnector<T> ──▶ Page UI (onLoaded)        │
└─────────────────────────────────────────────────────────────────────┘
Use code with caution.

Prerequisites

• Flutter SDK: >=3.10.0 (Dart >=3.0.0 required for sealed class and pattern matching)
• Core Package: flutter_bloc

Getting Started

1. Clone the repository:bash
git clone <repository-url>
cd <project-directory>
Use code with caution.
2. Install dependencies:bash
flutter pub get
Use code with caution.
3. Verify static analysis:bash
dart analyze
Use code with caution.
4. Run the application:bash
flutter run
Use code with caution.

Feature & API Code Generation

Use create_bloc_feature.dart from the project root to scaffold new features or add endpoints to existing ones.

Interactive Mode (Recommended)

Lists all available feature tags from Swagger and displays [ADDED] vs [ NEW ] endpoints:
bash
dart create_bloc_feature.dart
Use code with caution.

Direct CLI Mode

Target a specific feature tag (and optionally pass a custom Swagger URL):
bash
# Generate or update the "pet" feature using the configured Swagger host
dart create_bloc_feature.dart pet

# Override the Swagger JSON host URL
dart create_bloc_feature.dart store https://your-api.com/v2/swagger.json
Use code with caution.

Project Structure

text
├── create_bloc_feature.dart                    # Pure-Dart Swagger feature & endpoint generator
└── lib/
    ├── main.dart                                 # App entry point (DI & Router initialization)
    ├── core/
    │   ├── di/
    │   │   └── service_locator.dart              # Central dependency injection container
    │   ├── network/
    │   │   └── api_client.dart                   # Shared HTTP client, headers & auth tokens
    │   └── router/
    │       └── app_router.dart                   # Central named routes & Navigator generator
    └── features/
        └── <feature_name>/
            ├── data/
            │   ├── models/
            │   │   └── <feature>_models.dart     # Typed DTO models (fromJson / toJson)
            │   ├── datasources/
            │   │   └── <feature>_remote_datasource.dart # HTTP calls & response parsing
            │   └── repositories/
            │       └── <feature>_repository_impl.dart   # Repository implementation
            ├── domain/
            │   ├── repositories/
            │   │   └── <feature>_repository.dart # Abstract domain contract
            │   └── usecases/
            │       └── <feature>_usecases.dart   # Business logic per endpoint
            └── presentation/
                ├── bloc/
                │   ├── <feature>_event.dart      # Sealed BLoC events
                │   ├── <feature>_state.dart      # Sealed BLoC states
                │   └── <feature>_bloc.dart       # Event handlers wired to UseCases
                └── pages/
                    └── <feature>_page.dart       # StateConnector<T> & feature screen UI
Use code with caution.

Layer Responsibilities


Layer	File	Responsibility	Customization Policy
Data (Edge)
	*_models.dart
*_remote_datasource.dart	Sanitizes query/body inputs, parses raw JSON into null-safe Dart types, and throws HttpException on non-2xx responses.	Auto-generated. Do not manually edit inside // === END ... === markers.
Data (Plumbing)
	*_repository_impl.dart	Delegates calls to RemoteDataSource and handles local caching or multi-source fallbacks.	Auto-generated. Add custom methods below // === END REPO IMPL ===.
Domain (Logic)
	*_usecases.dart	Encapsulates app-specific business rules (filtering, sorting, validation, calculations) before data reaches the BLoC.	Developer-owned. Edit inside each UseCase's call() method freely.
Presentation (State)
	*_bloc.dart
*_event.dart
*_state.dart	Executes UseCases on incoming events and emits Loading, Success<T>, or Failure.	Auto-generated. Add custom handlers below // === END ... === markers.
Presentation (UI)
	*_page.dart	Uses <Feature>StateConnector<T> to handle loading/error states and renders widgets in onLoaded.	Developer-owned. Build your UI inside onLoaded.

Layer ResponsibilitiesExport to Sheets

Usage Examples


1. Initializing DI & Routing (lib/main.dart)

dart
import 'package:flutter/material.dart';
import 'core/di/service_locator.dart';
import 'core/router/app_router.dart';

void main() {
  // Initialize ApiClient and all generated feature dependencies
  sl.init(bearerToken: 'YOUR_AUTH_TOKEN');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App',
      initialRoute: AppRoutes.pet,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}
Use code with caution.

2. Adding Business Logic (domain/usecases/pet_usecases.dart)

dart
class FindPetsByStatusUseCase {
  final PetRepository _repository;
  const FindPetsByStatusUseCase(this._repository);

  Future<List<Pet>> call({List<String>? status}) async {
    final pets = await _repository.findPetsByStatus(status: status);

    // Apply custom business rules before data reaches the UI
    final validPets = pets.where((p) => (p.name ?? '').trim().isNotEmpty).toList();
    validPets.sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));
    return validPets;
  }
}
Use code with caution.

3. Connecting UI to Loaded State (presentation/pages/pet_page.dart)

dart
class PetPage extends StatelessWidget {
  const PetPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Available Pets')),
      body: PetStateConnector<List<Pet>>(
        initialEvent: const FindPetsByStatusEvent(status: ['available']),
        onLoaded: (context, pets, bloc) {
          return ListView.builder(
            itemCount: pets.length,
            itemBuilder: (_, index) {
              final pet = pets[index];
              return ListTile(
                title: Text(pet.name ?? 'Unnamed'),
Use code with caution.