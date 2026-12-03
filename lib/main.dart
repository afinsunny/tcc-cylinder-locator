import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app_scope.dart';
import 'core/id_parser.dart';
import 'data/cylinder_repository.dart';
import 'data/json_cylinder_repository.dart';
import 'screens/find_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/records_screen.dart';
import 'screens/scan_screen.dart';
import 'services/ocr_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationDocumentsDirectory();
  final parser = IdParser();
  runApp(TccApp(
    repo: JsonCylinderRepository(dir),
    ocr: OcrService(parser: parser),
    parser: parser,
  ));
}

class TccApp extends StatelessWidget {
  final CylinderRepository repo;
  final OcrService ocr;
  final IdParser parser;
  final ValueNotifier<int> dataVersion = ValueNotifier(0);
  TccApp(
      {super.key, required this.repo, required this.ocr, required this.parser});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repo: repo,
      ocr: ocr,
      parser: parser,
      dataVersion: dataVersion,
      child: MaterialApp(
        title: 'TCC Cylinder Locator',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
          useMaterial3: true,
        ),
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  static const _pages = [
    ScanScreen(),
    FindScreen(),
    OrdersScreen(),
    RecordsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.document_scanner), label: 'Scan'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Find'),
          NavigationDestination(
              icon: Icon(Icons.local_shipping), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'Records'),
        ],
      ),
    );
  }
}
