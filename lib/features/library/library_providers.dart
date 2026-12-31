import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'library_database.dart';

final libraryDatabaseProvider = ChangeNotifierProvider<LibraryDatabase>((ref) => LibraryDatabase());
