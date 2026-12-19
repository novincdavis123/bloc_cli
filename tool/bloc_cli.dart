import 'dart:convert';
import 'dart:io';

void main(List<String> args) async {
  // =========================================================================
  // CONFIGURATION: Live Swagger Host URL & Reviewed Blueprint Path
  // =========================================================================
  const defaultSwaggerUrl = 'https://petstore.swagger.io/v2/swagger.json';
  const bearerToken = ''; // Optional auth token for Swagger docs
  const templateDirPath = 'lib/features/_template';
  // =========================================================================

  // MODE 1: Extract reviewed feature into `lib/features/_template/`
  if (args.contains('--extract')) {
    final target = args.firstWhere(
      (a) => !a.startsWith('--'),
      orElse: () => '',
    );
    if (target.isEmpty) {
      print('Usage: dart tool/bloc_cli.dart --extract <feature_slug>');
      return;
    }
    await _extractBlueprint(target, templateDirPath);
    return;
  }

  // MODE 2: Cleanly remove a feature (folder + DI + Router entries)
  if (args.contains('--remove')) {
    final target = args.firstWhere(
      (a) => !a.startsWith('--'),
      orElse: () => '',
    );
    if (target.isEmpty) {
      print('Usage: dart tool/bloc_cli.dart --remove <feature_slug>');
      return;
    }
    await _removeFeature(target);
    return;
  }

  // MODE 3 (Default): Generate / Add Endpoints from Live Swagger Spec
  final positional = args.where((a) => !a.startsWith('--')).toList();
  final swaggerUrl = positional.length > 1
      ? positional[1].trim()
      : defaultSwaggerUrl;

  print('Fetching live Swagger spec from $swaggerUrl...');
  final spec = await _loadSwaggerFromUrl(swaggerUrl, bearerToken: bearerToken);
  final paths = spec['paths'] as Map<String, dynamic>? ?? <String, dynamic>{};

  final allTags = <String>{};
  paths.forEach((_, pathItem) {
    if (pathItem is Map<String, dynamic>) {
      pathItem.forEach((_, op) {
        if (op is Map<String, dynamic> && op['tags'] is List) {
          for (final t in op['tags']) {
            allTags.add(t.toString());
          }
        }
      });
    }
  });

  String targetTag;
  if (positional.isNotEmpty) {
    targetTag = positional[0].trim();
  } else {
    final tagList = allTags.toList();
    print('\nAvailable Features (Tags):');
    for (var i = 0; i < tagList.length; i++) {
      print('  [${i + 1}] ${tagList[i]}');
    }
    stdout.write('\nSelect feature number or name: ');
    final input = stdin.readLineSync()?.trim() ?? '';
    final idx = int.tryParse(input);
    targetTag = (idx != null && idx >= 1 && idx <= tagList.length)
        ? tagList[idx - 1]
        : input;
  }

  final featureEndpoints = <Map<String, dynamic>>[];
  paths.forEach((rawPath, pathItem) {
    if (pathItem is! Map<String, dynamic>) return;
    final pathLevelParams = (pathItem['parameters'] as List?) ?? <dynamic>[];

    pathItem.forEach((httpMethod, operation) {
      final methodUpper = httpMethod.toUpperCase();
      if (!['GET', 'POST', 'PUT', 'DELETE', 'PATCH'].contains(methodUpper))
        return;
      if (operation is! Map<String, dynamic>) return;

      final tags =
          (operation['tags'] as List?)
              ?.map((e) => e.toString().toLowerCase())
              .toList() ??
          <String>[];
      if (!tags.contains(targetTag.toLowerCase())) return;

      final rawOpId =
          operation['operationId']?.toString() ??
          '${httpMethod}_${rawPath.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';
      featureEndpoints.add({
        'path': rawPath,
        'method': methodUpper,
        'funcName': _toCamelCase(rawOpId),
        'summary': operation['summary']?.toString() ?? '',
        'operation': operation,
        'pathLevelParams': pathLevelParams,
      });
    });
  });

  if (featureEndpoints.isEmpty) {
    print('No endpoints found for feature tag "$targetTag".');
    return;
  }

  final slug = targetTag.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final pascal = _toPascalCase(targetTag);
  final baseDir = 'lib/features/$slug';

  final dsFile = File(
    '$baseDir/data/datasources/${slug}_remote_datasource.dart',
  );
  final existingDsContent = await dsFile.exists()
      ? await dsFile.readAsString()
      : '';

  print('\nFound ${featureEndpoints.length} APIs inside "$targetTag":');
  for (var i = 0; i < featureEndpoints.length; i++) {
    final ep = featureEndpoints[i];
    final status = existingDsContent.contains('${ep['funcName']}(')
        ? '[ADDED]'
        : '[ NEW ]';
    final desc = ep['summary'].toString().isNotEmpty
        ? ' - ${ep['summary']}'
        : '';
    print(
      '  [${i + 1}] $status ${ep['method'].toString().padRight(6)} ${ep['path']} (${ep['funcName']})$desc',
    );
  }

  stdout.write('\nEnter numbers to add (e.g. 1,3), "all", or "q" to quit: ');
  final choice = stdin.readLineSync()?.trim().toLowerCase() ?? '';
  if (choice.isEmpty || choice == 'q') return;

  final selectedIndices = <int>{};
  if (choice == 'all') {
    for (var i = 0; i < featureEndpoints.length; i++) {
      selectedIndices.add(i);
    }
  } else {
    for (final part in choice.split(',')) {
      final numVal = int.tryParse(part.trim());
      if (numVal != null && numVal >= 1 && numVal <= featureEndpoints.length) {
        selectedIndices.add(numVal - 1);
      }
    }
  }

  if (selectedIndices.isEmpty) {
    print('No valid endpoints selected.');
    return;
  }

  await _ensureCoreFilesIfMissing(spec);
  await _cloneBlueprintIfMissing(
    templateDirPath: templateDirPath,
    targetDirPath: baseDir,
    slug: slug,
    pascal: pascal,
  );
  await _registerFeatureInCore(slug, pascal);

  for (final idx in selectedIndices) {
    final ep = featureEndpoints[idx];
    await _injectEndpointAcrossLayers(
      spec: spec,
      baseDir: baseDir,
      slug: slug,
      pascal: pascal,
      targetPath: ep['path'],
      targetMethod: ep['method'],
      operation: ep['operation'],
      pathLevelParams: ep['pathLevelParams'],
    );
  }

  print('\nDone! "$pascal" wired cleanly at $baseDir/');
}

// ===========================================================================
// MODE 1: BLUEPRINT EXTRACTOR (`--extract`)
// ===========================================================================
Future<void> _extractBlueprint(String rawSlug, String targetDirPath) async {
  final slug = rawSlug.trim().toLowerCase();
  final pascal = _toPascalCase(slug);
  final camel = _toCamelCase(slug);

  final sourceDir = Directory('lib/features/$slug');
  if (!await sourceDir.exists()) {
    print('Error: Source feature "lib/features/$slug" does not exist.');
    return;
  }

  final targetDir = Directory(targetDirPath);
  if (await targetDir.exists()) await targetDir.delete(recursive: true);
  await targetDir.create(recursive: true);

  int count = 0;
  await for (final entity in sourceDir.list(recursive: true)) {
    if (entity is! File) continue;

    final relativePath = entity.path
        .substring(sourceDir.path.length)
        .replaceAll('\\', '/')
        .replaceAll(slug, '__feature__');

    var content = await entity.readAsString();
    content = _cleanGeneratedSections(content, relativePath);
    content = content
        .replaceAll(pascal, '__Feature__')
        .replaceAll(slug, '__feature__');
    if (camel != slug) content = content.replaceAll(camel, '__feature__');

    final destFile = File('$targetDirPath$relativePath');
    await destFile.parent.create(recursive: true);
    await destFile.writeAsString(content);
    count++;
  }

  await _excludeTemplateInAnalyzer();
  print('Extracted $count blueprint files into $targetDirPath/');
}

String _cleanGeneratedSections(String content, String relativePath) {
  if (relativePath.endsWith('_models.dart')) {
    return '// GENERATED DATA MODELS FOR FEATURE: __Feature__\n';
  }
  if (relativePath.endsWith('_usecases.dart')) {
    return '''
// DOMAIN USECASES FOR FEATURE: __Feature__
import '../../data/models/__feature___models.dart';
import '../repositories/__feature___repository.dart';

// === END USECASES ===
''';
  }

  final patterns = <RegExp>[
    RegExp(
      r'(abstract class \w+RemoteDataSource \{)[\s\S]*?(// === END INTERFACE ===)',
    ),
    RegExp(
      r'(\w+RemoteDataSourceImpl\(this\._client\);)[\s\S]*?(// === END IMPL ===)',
    ),
    RegExp(
      r'(abstract class \w+Repository \{)[\s\S]*?(// === END REPO INTERFACE ===)',
    ),
    RegExp(
      r'(\w+RepositoryImpl\(this\._remoteDataSource\);)[\s\S]*?(// === END REPO IMPL ===)',
    ),
    RegExp(
      r'(sealed class \w+Event \{\s*const \w+Event\(\);\s*\})[\s\S]*?(// === END EVENTS ===)',
    ),
    RegExp(
      r'(class \w+Bloc extends Bloc<[^>]+> \{)[\s\S]*?(// === END USECASE FIELDS ===)',
    ),
    RegExp(r'(\w+Bloc\(\{)[\s\S]*?(// === END CTOR PARAMS ===)'),
    RegExp(r'(\}\)\s*:)[\s\S]*?(// === END CTOR INITS ===)'),
    RegExp(
      r'(super\(const \w+Initial\(\)\) \{)[\s\S]*?(// === END EVENT REGISTRATIONS ===)',
    ),
    RegExp(r'(return \w+Bloc\()[\s\S]*?(// === END FACTORY WIRING ===)'),
    RegExp(
      r'(return \w+Bloc\.fromRepository\(repo\);\s*\})[\s\S]*?(// === END EVENT HANDLERS ===)',
    ),
  ];

  var cleaned = content;
  for (final pattern in patterns) {
    cleaned = cleaned.replaceFirstMapped(
      pattern,
      (m) => '${m.group(1)}\n  ${m.group(2)}',
    );
  }
  return cleaned;
}

Future<void> _excludeTemplateInAnalyzer() async {
  final file = File('analysis_options.yaml');
  if (!await file.exists()) return;
  var content = await file.readAsString();
  if (content.contains('lib/features/_template/**')) return;

  if (content.contains('analyzer:')) {
    content = content.contains('exclude:')
        ? content.replaceFirst(
            'exclude:',
            'exclude:\n    - lib/features/_template/**',
          )
        : content.replaceFirst(
            'analyzer:',
            'analyzer:\n  exclude:\n    - lib/features/_template/**',
          );
  } else {
    content =
        '$content\nanalyzer:\n  exclude:\n    - lib/features/_template/**\n';
  }
  await file.writeAsString(content);
}

// ===========================================================================
// MODE 2: FEATURE REMOVER (`--remove`)
// ===========================================================================
Future<void> _removeFeature(String rawSlug) async {
  final slug = rawSlug.trim().toLowerCase();
  final pascal = _toPascalCase(slug);
  final camel = _toCamelCase(slug);

  final featureDir = Directory('lib/features/$slug');
  if (await featureDir.exists()) {
    await featureDir.delete(recursive: true);
    print('Deleted folder: lib/features/$slug');
  }

  final diFile = File('lib/core/di/service_locator.dart');
  if (await diFile.exists()) {
    var di = await diFile.readAsString();
    di = di.replaceAll(
      RegExp("import '../../features/$slug/[^']+';\\r?\\n?"),
      '',
    );
    di = di.replaceAll(
      RegExp(
        r'\s*// ' +
            pascal +
            r' Feature DI[\s\S]*?registerFactory<' +
            pascal +
            r'Bloc>\([^;]+;\r?\n?',
      ),
      '\n',
    );
    await diFile.writeAsString(di);
    print('Cleaned DI entries for $pascal in service_locator.dart');
  }

  final routerFile = File('lib/core/router/app_router.dart');
  if (await routerFile.exists()) {
    var router = await routerFile.readAsString();
    router = router.replaceAll(
      RegExp("import '../../features/$slug/[^']+';\\r?\\n?"),
      '',
    );
    router = router.replaceAll(
      RegExp("\\s*static const String $camel = '/$slug';\\r?\\n?"),
      '\n',
    );
    router = router.replaceAll(
      RegExp(
        r'\s*case AppRoutes\.' +
            camel +
            r':[\s\S]*?return MaterialPageRoute\([^;]+;\r?\n?',
      ),
      '\n',
    );
    await routerFile.writeAsString(router);
    print('Cleaned Router entries for $pascal in app_router.dart');
  }
}

// ===========================================================================
// MODE 3: CLONE, CORE SETUP & SWAGGER ENDPOINT INJECTION
// ===========================================================================
Future<void> _ensureCoreFilesIfMissing(Map<String, dynamic> spec) async {
  String baseUrl = 'https://example.com';
  if (spec['servers'] != null && (spec['servers'] as List).isNotEmpty) {
    baseUrl = spec['servers'][0]['url'].toString();
  } else if (spec['host'] != null) {
    final scheme = (spec['schemes'] as List?)?.first ?? 'https';
    baseUrl = '$scheme://${spec['host']}${spec['basePath'] ?? ''}';
  }

  final clientFile = File('lib/core/network/api_client.dart');
  if (!await clientFile.exists()) {
    await clientFile.parent.create(recursive: true);
    await clientFile.writeAsString('''
import 'dart:convert';
import 'dart:io';

class ApiClient {
  final String baseUrl;
  String? bearerToken;
  final Map<String, String> defaultHeaders;
  final HttpClient _client = HttpClient();

  ApiClient({
    this.baseUrl = '$baseUrl',
    this.bearerToken,
    this.defaultHeaders = const {},
  });

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? queryParams,
    dynamic body,
  }) async {
    var uri = Uri.parse('\$baseUrl\$path');
    if (queryParams != null && queryParams.isNotEmpty) {
      final cleanParams = <String, String>{};
      queryParams.forEach((k, v) {
        if (v != null) cleanParams[k] = v.toString();
      });
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...cleanParams});
    }

    final request = await _client.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    defaultHeaders.forEach((k, v) => request.headers.set(k, v));

    if (bearerToken != null && bearerToken!.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer \$bearerToken');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }

    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return responseBody.isNotEmpty ? jsonDecode(responseBody) : null;
    }
    throw HttpException('HTTP \${response.statusCode}: \$responseBody', uri: uri);
  }

  void close() => _client.close();
}
''');
  }

  final diFile = File('lib/core/di/service_locator.dart');
  if (!await diFile.exists()) {
    await diFile.parent.create(recursive: true);
    await diFile.writeAsString('''
import '../network/api_client.dart';
// === END DI IMPORTS ===

class ServiceLocator {
  ServiceLocator._();
  static final ServiceLocator instance = ServiceLocator._();

  final Map<Type, dynamic> _singletons = <Type, dynamic>{};
  final Map<Type, dynamic Function()> _factories = <Type, dynamic Function()>{};

  void registerSingleton<T>(T instance) => _singletons[T] = instance;
  void registerFactory<T>(T Function() factory) => _factories[T] = factory;

  T get<T>() {
    if (_singletons.containsKey(T)) return _singletons[T] as T;
    if (_factories.containsKey(T)) return _factories[T]!() as T;
    throw StateError('Service of type \$T is not registered in ServiceLocator.');
  }

  void init({String? bearerToken}) {
    final apiClient = ApiClient(bearerToken: bearerToken);
    registerSingleton<ApiClient>(apiClient);

    // === END FEATURE REGISTRATIONS ===
  }
}

final sl = ServiceLocator.instance;
''');
  }

  final routerFile = File('lib/core/router/app_router.dart');
  if (!await routerFile.exists()) {
    await routerFile.parent.create(recursive: true);
    await routerFile.writeAsString('''
import 'package:flutter/material.dart';
import '../di/service_locator.dart';
import '../network/api_client.dart';
// === END ROUTER IMPORTS ===

class AppRoutes {
  // === END ROUTE CONSTANTS ===
}

class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final client = sl.get<ApiClient>();

    switch (settings.name) {
      // === END ROUTE CASES ===
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(child: Text('Route not found: \${settings.name}')),
          ),
        );
    }
  }
}
''');
  }
}

Future<void> _cloneBlueprintIfMissing({
  required String templateDirPath,
  required String targetDirPath,
  required String slug,
  required String pascal,
}) async {
  final templateDir = Directory(templateDirPath);
  if (!await templateDir.exists()) {
    throw StateError(
      'Blueprint folder "$templateDirPath" not found. Run --extract first.',
    );
  }

  await for (final entity in templateDir.list(recursive: true)) {
    if (entity is! File) continue;

    final relativePath = entity.path
        .substring(templateDir.path.length)
        .replaceAll('\\', '/')
        .replaceAll('__feature__', slug)
        .replaceAll('__Feature__', pascal);

    final destFile = File('$targetDirPath$relativePath');
    if (await destFile.exists()) continue;

    await destFile.parent.create(recursive: true);
    var content = await entity.readAsString();
    content = content
        .replaceAll('__feature__', slug)
        .replaceAll('__Feature__', pascal);
    await destFile.writeAsString(content);
  }
}

Future<void> _registerFeatureInCore(String slug, String pascal) async {
  final camel = _toCamelCase(slug);

  const diPath = 'lib/core/di/service_locator.dart';
  await _insertBeforeMarker(
    filePath: diPath,
    marker: '// === END DI IMPORTS ===',
    uniqueCheck: '${slug}_bloc.dart',
    codeBlock:
        '''
import '../../features/$slug/data/datasources/${slug}_remote_datasource.dart';
import '../../features/$slug/data/repositories/${slug}_repository_impl.dart';
import '../../features/$slug/domain/repositories/${slug}_repository.dart';
import '../../features/$slug/presentation/bloc/${slug}_bloc.dart';''',
  );

  await _insertBeforeMarker(
    filePath: diPath,
    marker: '// === END FEATURE REGISTRATIONS ===',
    uniqueCheck: 'registerFactory<${pascal}Bloc>',
    codeBlock:
        '''
    // $pascal Feature DI
    registerSingleton<${pascal}RemoteDataSource>(${pascal}RemoteDataSourceImpl(apiClient));
    registerSingleton<${pascal}Repository>(${pascal}RepositoryImpl(get<${pascal}RemoteDataSource>()));
    registerFactory<${pascal}Bloc>(() => ${pascal}Bloc.fromRepository(get<${pascal}Repository>()));''',
  );

  const routerPath = 'lib/core/router/app_router.dart';
  await _insertBeforeMarker(
    filePath: routerPath,
    marker: '// === END ROUTER IMPORTS ===',
    uniqueCheck: '${slug}_page.dart',
    codeBlock:
        "import '../../features/$slug/presentation/pages/${slug}_page.dart';",
  );

  await _insertBeforeMarker(
    filePath: routerPath,
    marker: '// === END ROUTE CONSTANTS ===',
    uniqueCheck: 'static const String $camel =',
    codeBlock: "  static const String $camel = '/$slug';",
  );

  await _insertBeforeMarker(
    filePath: routerPath,
    marker: '// === END ROUTE CASES ===',
    uniqueCheck: 'case AppRoutes.$camel:',
    codeBlock:
        '''
      case AppRoutes.$camel:
        return MaterialPageRoute(builder: (_) => ${pascal}Page(apiClient: client));''',
  );
}

Future<void> _injectEndpointAcrossLayers({
  required Map<String, dynamic> spec,
  required String baseDir,
  required String slug,
  required String pascal,
  required String targetPath,
  required String targetMethod,
  required Map<String, dynamic> operation,
  required List<dynamic> pathLevelParams,
}) async {
  final neededSchemaNames = <String>{};
  final inlineSchemas = <String, Map<String, dynamic>>{};

  final rawOpId =
      operation['operationId']?.toString() ??
      '${targetMethod.toLowerCase()}_${targetPath.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';
  final funcName = _toCamelCase(rawOpId);
  final pascalOp = _toPascalCase(funcName);

  final allParams = <dynamic>[
    ...pathLevelParams,
    ...((operation['parameters'] as List?) ?? <dynamic>[]),
  ];
  final requiredArgs = <String>[];
  final optionalArgs = <String>[];
  final passArgs = <String>[];
  final eventFields = <Map<String, dynamic>>[];
  final queryMapEntries = <String>[];
  var interpolatedPath = targetPath;
  String? bodyType;
  bool bodyRequired = false;

  for (final p in allParams) {
    if (p is! Map<String, dynamic>) continue;
    final paramName = p['name']?.toString() ?? '';
    final cleanParam = _sanitizeField(paramName);
    final inType = p['in']?.toString();
    final isReq = p['required'] == true;
    final schema = (p['schema'] as Map<String, dynamic>?) ?? p;
    final dartType = _resolveDartType(
      schema,
      '${pascalOp}Param',
      inlineSchemas,
      neededSchemaNames,
    );

    if (inType == 'path') {
      requiredArgs.add('$dartType $cleanParam');
      passArgs.add(cleanParam);
      eventFields.add({
        'name': cleanParam,
        'type': dartType,
        'required': true,
        'named': false,
      });
      interpolatedPath = interpolatedPath.replaceAll(
        '{$paramName}',
        '\$$cleanParam',
      );
    } else if (inType == 'query') {
      optionalArgs.add('$dartType? $cleanParam');
      passArgs.add('$cleanParam: $cleanParam');
      eventFields.add({
        'name': cleanParam,
        'type': '$dartType?',
        'required': false,
        'named': true,
      });
      queryMapEntries.add(
        "if ($cleanParam != null) '$paramName': $cleanParam,",
      );
    } else if (inType == 'body') {
      bodyType = _resolveDartType(
        schema,
        '${pascalOp}Request',
        inlineSchemas,
        neededSchemaNames,
      );
      bodyRequired = isReq;
    }
  }

  final reqBody = operation['requestBody'] as Map<String, dynamic>?;
  if (reqBody != null) {
    bodyRequired = reqBody['required'] == true;
    final content = reqBody['content'] as Map<String, dynamic>?;
    final jsonSchema =
        (content?['application/json'] ??
        content?['*/*'] ??
        (content?.values.isNotEmpty == true
            ? content!.values.first
            : null))?['schema'];
    if (jsonSchema is Map<String, dynamic>) {
      bodyType = _resolveDartType(
        jsonSchema,
        '${pascalOp}Request',
        inlineSchemas,
        neededSchemaNames,
      );
    }
  }

  if (bodyType != null) {
    optionalArgs.add(
      bodyRequired ? 'required $bodyType body' : '$bodyType? body',
    );
    passArgs.add('body: body');
    eventFields.add({
      'name': 'body',
      'type': bodyRequired ? bodyType : '$bodyType?',
      'required': bodyRequired,
      'named': true,
    });
  }

  final responses =
      operation['responses'] as Map<String, dynamic>? ?? <String, dynamic>{};
  Map<String, dynamic>? successResp;
  for (final code in ['200', '201', '202', 'default']) {
    if (responses[code] is Map<String, dynamic>) {
      successResp = responses[code] as Map<String, dynamic>;
      break;
    }
  }

  Map<String, dynamic>? respSchema;
  if (successResp != null) {
    if (successResp[r'$ref'] != null) {
      respSchema = successResp;
    } else if (successResp['schema'] is Map<String, dynamic>) {
      respSchema = successResp['schema'] as Map<String, dynamic>;
    } else if (successResp['content'] is Map<String, dynamic>) {
      final c = successResp['content'] as Map<String, dynamic>;
      respSchema =
          (c['application/json'] ?? c['*/*'] ?? c.values.firstOrNull)?['schema']
              as Map<String, dynamic>?;
    }
  }

  final returnType = respSchema != null
      ? _resolveDartType(
          respSchema,
          '${pascalOp}Response',
          inlineSchemas,
          neededSchemaNames,
        )
      : 'dynamic';

  final paramSig = <String>[
    ...requiredArgs,
    if (optionalArgs.isNotEmpty) '{${optionalArgs.join(', ')}}',
  ].join(', ');

  final passArgsStr = passArgs.join(', ');
  final queryArg = queryMapEntries.isNotEmpty
      ? ',\n      queryParams: {\n        ${queryMapEntries.join('\n        ')}\n      }'
      : '';
  final bodyArg = bodyType != null
      ? ',\n      body: ${_serializeExpression('body', bodyType, !bodyRequired)}'
      : '';

  final sig = '  Future<$returnType> $funcName($paramSig);';
  await _insertBeforeMarker(
    filePath: '$baseDir/data/datasources/${slug}_remote_datasource.dart',
    marker: '// === END INTERFACE ===',
    uniqueCheck: '$funcName($paramSig);',
    codeBlock: sig,
  );
  await _insertBeforeMarker(
    filePath: '$baseDir/data/datasources/${slug}_remote_datasource.dart',
    marker: '// === END IMPL ===',
    uniqueCheck: '$funcName($paramSig) async',
    codeBlock:
        '''
  /// $targetMethod $targetPath
  @override
  Future<$returnType> $funcName($paramSig) async {
    final res = await _client.request('$targetMethod', '$interpolatedPath'$queryArg$bodyArg);
    return ${_deserializeExpression('res', returnType)};
  }''',
  );

  await _insertBeforeMarker(
    filePath: '$baseDir/domain/repositories/${slug}_repository.dart',
    marker: '// === END REPO INTERFACE ===',
    uniqueCheck: '$funcName($paramSig);',
    codeBlock: sig,
  );
  await _insertBeforeMarker(
    filePath: '$baseDir/data/repositories/${slug}_repository_impl.dart',
    marker: '// === END REPO IMPL ===',
    uniqueCheck: 'Future<$returnType> $funcName(',
    codeBlock:
        '''
  @override
  Future<$returnType> $funcName($paramSig) {
    return _remoteDataSource.$funcName($passArgsStr);
  }''',
  );

  final useCaseClass = '${pascalOp}UseCase';
  await _insertBeforeMarker(
    filePath: '$baseDir/domain/usecases/${slug}_usecases.dart',
    marker: '// === END USECASES ===',
    uniqueCheck: 'class $useCaseClass ',
    codeBlock:
        '''
class $useCaseClass {
  final ${pascal}Repository _repository;
  const $useCaseClass(this._repository);

  Future<$returnType> call($paramSig) async {
    final result = await _repository.$funcName($passArgsStr);
    return result;
  }
}''',
  );

  final evName = '${pascalOp}Event';
  final evBuf = StringBuffer();
  if (eventFields.isEmpty) {
    evBuf.writeln(
      'class $evName extends ${pascal}Event {\n  const $evName();\n}',
    );
  } else {
    evBuf.writeln('class $evName extends ${pascal}Event {');
    for (final f in eventFields) {
      evBuf.writeln('  final ${f['type']} ${f['name']};');
    }
    final posArgs = eventFields
        .where((f) => f['named'] == false)
        .map((f) => 'this.${f['name']}')
        .toList();
    final namedArgs = eventFields
        .where((f) => f['named'] == true)
        .map(
          (f) => f['required'] == true
              ? 'required this.${f['name']}'
              : 'this.${f['name']}',
        )
        .toList();
    final ctorSig = <String>[
      ...posArgs,
      if (namedArgs.isNotEmpty) '{${namedArgs.join(', ')}}',
    ].join(', ');
    evBuf.writeln('\n  const $evName($ctorSig);\n}');
  }

  await _insertBeforeMarker(
    filePath: '$baseDir/presentation/bloc/${slug}_event.dart',
    marker: '// === END EVENTS ===',
    uniqueCheck: 'class $evName ',
    codeBlock: evBuf.toString().trimRight(),
  );

  final useCaseField = '_${funcName}UseCase';
  final callArgs = eventFields
      .map(
        (f) => f['named'] == true
            ? '${f['name']}: event.${f['name']}'
            : 'event.${f['name']}',
      )
      .join(', ');

  final blocPath = '$baseDir/presentation/bloc/${slug}_bloc.dart';
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END USECASE FIELDS ===',
    uniqueCheck: 'final $useCaseClass $useCaseField;',
    codeBlock: '  final $useCaseClass $useCaseField;',
  );
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END CTOR PARAMS ===',
    uniqueCheck: 'required $useCaseClass ${funcName}UseCase,',
    codeBlock: '    required $useCaseClass ${funcName}UseCase,',
  );
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END CTOR INITS ===',
    uniqueCheck: '$useCaseField = ${funcName}UseCase,',
    codeBlock: '        $useCaseField = ${funcName}UseCase,',
  );
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END FACTORY WIRING ===',
    uniqueCheck: '${funcName}UseCase: $useCaseClass(repo),',
    codeBlock: '      ${funcName}UseCase: $useCaseClass(repo),',
  );
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END EVENT REGISTRATIONS ===',
    uniqueCheck: 'on<$evName>',
    codeBlock: '    on<$evName>(_on$pascalOp);',
  );
  await _insertBeforeMarker(
    filePath: blocPath,
    marker: '// === END EVENT HANDLERS ===',
    uniqueCheck: '_on$pascalOp(',
    codeBlock:
        '''
  Future<void> _on$pascalOp(
    $evName event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading('$funcName'));
    try {
      final result = await $useCaseField($callArgs);
      emit(${pascal}Success<$returnType>(action: '$funcName', data: result));
    } catch (e) {
      emit(${pascal}Failure(action: '$funcName', message: e.toString()));
    }
  }''',
  );

  final rootSchemas =
      (spec['components']?['schemas'] ?? spec['definitions'])
          as Map<String, dynamic>? ??
      <String, dynamic>{};
  final schemasToGenerate = <String, Map<String, dynamic>>{};
  final queue = <String>[...neededSchemaNames];

  while (queue.isNotEmpty) {
    final key = queue.removeAt(0);
    if (schemasToGenerate.containsKey(key)) continue;
    final raw = rootSchemas[key] ?? inlineSchemas[key];
    if (raw is Map<String, dynamic>) {
      schemasToGenerate[key] = raw;
      final nested = <String>{};
      collectNestedRefs(raw, nested);
      for (final r in nested) {
        if (!schemasToGenerate.containsKey(r)) queue.add(r);
      }
    }
  }
  inlineSchemas.forEach((k, v) => schemasToGenerate.putIfAbsent(k, () => v));
  final modelsFile = File('$baseDir/data/models/${slug}_models.dart');
  var modelsContent = await modelsFile.readAsString();
  final newModelsBuf = StringBuffer();
  schemasToGenerate.forEach((rawName, schema) {
    final className = _toPascalCase(rawName);
    if (RegExp(r'\bclass\s+' + className + r'\b').hasMatch(modelsContent))
      return;
    final props = _extractMergedProperties(schema, rootSchemas);
    newModelsBuf.writeln('class $className {');
    if (props.isEmpty) {
      newModelsBuf.writeln('  final Map<String, dynamic> raw;');
      newModelsBuf.writeln('  $className([this.raw = const {}]);');
      newModelsBuf.writeln(
        '  factory $className.fromJson(dynamic json) => $className(json is Map<String, dynamic> ? json : {});',
      );
      newModelsBuf.writeln('  Map<String, dynamic> toJson() => raw;\n}\n');
      return;
    }
    final fields = <Map<String, String>>[];
    final extra = <String, Map<String, dynamic>>{};
    props.forEach((jsonKey, propDetails) {
      if (propDetails is! Map<String, dynamic>) return;
      final fName = _sanitizeField(jsonKey);
      final dType = _resolveDartType(
        propDetails,
        '$className${_toPascalCase(jsonKey)}',
        extra,
        neededSchemaNames,
      );
      fields.add({'jsonKey': jsonKey, 'field': fName, 'type': dType});
      newModelsBuf.writeln('  final $dType? $fName;');
    });
    newModelsBuf.writeln(
      '\n  $className({${fields.map((f) => 'this.${f['field']}').join(', ')}});',
    );
    newModelsBuf.writeln(
      '\n  factory $className.fromJson(Map<String, dynamic> json) => $className(',
    );
    for (final f in fields) {
      newModelsBuf.writeln(
        "    ${f['field']}: json['${f['jsonKey']}'] == null ? null : ${_deserializeExpression("json['${f['jsonKey']}']", f['type']!)},",
      );
    }
    newModelsBuf.writeln('  );');
    newModelsBuf.writeln('\n  Map<String, dynamic> toJson() => {');
    for (final f in fields) {
      newModelsBuf.writeln(
        "    if (${f['field']} != null) '${f['jsonKey']}': ${_serializeExpression(f['field']!, f['type']!, true)},",
      );
    }
    newModelsBuf.writeln('  };\n}\n');
  });
  if (newModelsBuf.isNotEmpty) {
    await modelsFile.writeAsString(
      '$modelsContent\n${newModelsBuf.toString()}',
    );
  }

  await _ensureImport(
    filePath: '$baseDir/presentation/pages/${slug}_page.dart',
    importLine: "import '../../data/models/${slug}_models.dart';",
  );
  await _ensureImport(
    filePath: '$baseDir/presentation/bloc/${slug}_bloc.dart',
    importLine: "import '../../data/models/${slug}_models.dart';",
  );
  await _ensureImport(
    filePath: '$baseDir/presentation/bloc/${slug}_event.dart',
    importLine: "import '../../data/models/${slug}_models.dart';",
  );

  print('  + Added [$targetMethod $targetPath] ($funcName) + $useCaseClass');
}

Future _insertBeforeMarker({
  required String filePath,
  required String marker,
  required String uniqueCheck,
  required String codeBlock,
}) async {
  final file = File(filePath);
  if (!await file.exists()) return;
  var content = await file.readAsString();
  if (content.contains(uniqueCheck) || !content.contains(marker)) return;
  content = content.replaceFirst(marker, '$codeBlock\n\n  $marker');
  await file.writeAsString(content);
}

Future<void> _ensureImport({
  required String filePath,
  required String importLine,
}) async {
  final file = File(filePath);
  if (!await file.exists()) return;
  var content = await file.readAsString();
  if (content.contains(importLine)) return;

  final lines = content.split('\n');
  int lastImportIdx = -1;
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].trimLeft().startsWith('import ')) {
      lastImportIdx = i;
    }
  }

  if (lastImportIdx != -1) {
    lines.insert(lastImportIdx + 1, importLine);
  } else {
    lines.insert(0, importLine);
  }
  await file.writeAsString(lines.join('\n'));
}

Future<Map<String, dynamic>> _loadSwaggerFromUrl(
  String swaggerUrl, {
  String? bearerToken,
}) async {
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;
  final baseUri = Uri.parse(swaggerUrl);
  final candidates = [
    baseUri,
    if (!swaggerUrl.endsWith('.json')) ...[
      baseUri.replace(
        path: '${baseUri.path.replaceAll(RegExp(r'/$'), '')}/swagger.json',
      ),
      baseUri.replace(
        path: '${baseUri.path.replaceAll(RegExp(r'/$'), '')}/v2/swagger.json',
      ),
      baseUri.replace(
        path: '${baseUri.path.replaceAll(RegExp(r'/$'), '')}/v3/api-docs',
      ),
      baseUri.replace(
        path: '${baseUri.path.replaceAll(RegExp(r'/$'), '')}/openapi.json',
      ),
    ],
  ];
  try {
    for (final uri in candidates) {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (bearerToken != null && bearerToken.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $bearerToken',
        );
      }
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final trimmed = body.trimLeft();
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          trimmed.startsWith('{')) {
        final decoded = jsonDecode(trimmed) as Map<String, dynamic>;
        if (decoded.containsKey('paths') ||
            decoded.containsKey('openapi') ||
            decoded.containsKey('swagger')) {
          return decoded;
        }
      }
    }
    throw FormatException(
      'Could not find valid Swagger JSON at "$swaggerUrl".',
    );
  } finally {
    client.close();
  }
}

void collectNestedRefs(Map<String, dynamic> node, Set refs) {
  if (node[r'$ref'] != null) refs.add(node[r'$ref'].toString().split('/').last);
  node.forEach((key, value) {
    if (value is Map<String, dynamic>) {
      collectNestedRefs(value, refs);
    } else if (value is List) {
      for (final item in value) {
        if (item is Map<String, dynamic>) collectNestedRefs(item, refs);
      }
    }
  });
}

Map<String, dynamic> _extractMergedProperties(
  Map<String, dynamic> schema,
  Map<String, dynamic> rootSchemas,
) {
  final merged = <String, dynamic>{};
  if (schema['allOf'] is List) {
    for (final item in schema['allOf']) {
      if (item is Map<String, dynamic>) {
        if (item[r'$ref'] != null) {
          final target = rootSchemas[item[r'$ref'].toString().split('/').last];
          if (target is Map<String, dynamic>) {
            merged.addAll(_extractMergedProperties(target, rootSchemas));
          }
        } else if (item['properties'] is Map<String, dynamic>) {
          merged.addAll(item['properties'] as Map<String, dynamic>);
        }
      }
    }
  }
  if (schema['properties'] is Map<String, dynamic>) {
    merged.addAll(schema['properties'] as Map<String, dynamic>);
  }
  return merged;
}

String _resolveDartType(
  Map<String, dynamic> schema,
  String fallbackName,
  Map<String, Map<String, dynamic>> inlineSchemas,
  Set neededSchemas,
) {
  if (schema[r'$ref'] != null) {
    final rawRef = schema[r'$ref'].toString().split('/').last;
    neededSchemas.add(rawRef);
    return _toPascalCase(rawRef);
  }
  if (schema['allOf'] is List && (schema['allOf'] as List).isNotEmpty) {
    inlineSchemas[fallbackName] = schema;
    return _toPascalCase(fallbackName);
  }
  switch (schema['type']?.toString()) {
    case 'integer':
      return 'int';
    case 'number':
      return 'double';
    case 'boolean':
      return 'bool';
    case 'string':
      return 'String';
    case 'array':
      final items = schema['items'];
      if (items is Map<String, dynamic>) {
        return 'List<${_resolveDartType(items, '${fallbackName}Item', inlineSchemas, neededSchemas)}>';
      }
      return 'List';
    default:
      if (schema['properties'] is Map<String, dynamic>) {
        inlineSchemas[fallbackName] = schema;
        return _toPascalCase(fallbackName);
      }
      return schema['type'] == 'object' ? 'Map<String, dynamic>' : 'dynamic';
  }
}

String _deserializeExpression(String expr, String dartType) {
  if (dartType == 'dynamic') return expr;
  if (dartType == 'String') return '$expr.toString()';
  if (dartType == 'int') return '($expr as num).toInt()';
  if (dartType == 'double') return '($expr as num).toDouble()';
  if (dartType == 'bool') return '$expr as bool';
  if (dartType == 'Map<String, dynamic>') {
    return 'Map<String, dynamic>.from($expr as Map)';
  }
  if (dartType.startsWith('List<')) {
    final inner = dartType.substring(5, dartType.length - 1);
    return '($expr as List).map((e) => ${_deserializeExpression('e', inner)}).toList()';
  }
  return '$dartType.fromJson(Map<String, dynamic>.from($expr as Map))';
}

String _serializeExpression(String expr, String dartType, bool isNullable) {
  final q = isNullable ? '?' : '';
  if ([
    'String',
    'int',
    'double',
    'bool',
    'dynamic',
    'Map<String, dynamic>',
  ].contains(dartType)) {
    return expr;
  }
  if (dartType.startsWith('List<')) {
    final inner = dartType.substring(5, dartType.length - 1);
    if ([
      'String',
      'int',
      'double',
      'bool',
      'dynamic',
      'Map<String, dynamic>',
    ].contains(inner)) {
      return expr;
    }
    return '$expr$q.map((e) => e.toJson()).toList()';
  }
  return '$expr$q.toJson()';
}

String _sanitizeField(String name) {
  var clean = _toCamelCase(name);
  const reserved = {
    'class',
    'final',
    'var',
    'void',
    'default',
    'in',
    'is',
    'new',
    'return',
    'switch',
    'case',
  };
  if (reserved.contains(clean) || RegExp(r'^[0-9]').hasMatch(clean)) {
    clean = 'field$clean';
  }
  return clean;
}

String _toCamelCase(String input) {
  final parts = input
      .split(RegExp(r'[^a-zA-Z0-9]+'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'item';
  return parts.first[0].toLowerCase() +
      parts.first.substring(1) +
      parts.skip(1).map((w) => w[0].toUpperCase() + w.substring(1)).join();
}

String _toPascalCase(String input) {
  final parts = input
      .split(RegExp(r'[^a-zA-Z0-9]+'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'ApiModel';
  return parts.map((w) => w[0].toUpperCase() + w.substring(1)).join();
}
