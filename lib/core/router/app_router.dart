// CENTRAL FLUTTER APP ROUTER
import 'package:material_ui/material_ui.dart';

import '../di/service_locator.dart';
import '../network/api_client.dart';


  
  import '../../features/pet/presentation/pages/pet_page.dart';

  // === END ROUTER IMPORTS ===

class AppRoutes {

    static const String pet = '/pet';

  // === END ROUTE CONSTANTS ===
}

class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final client = sl.get<ApiClient>();

    switch (settings.name) {

        case AppRoutes.pet:
        return MaterialPageRoute(builder: (_) => PetPage(apiClient: client));

  // === END ROUTE CASES ===
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(child: Text('Route not found: ${settings.name}')),
          ),
        );
    }
  }
}
