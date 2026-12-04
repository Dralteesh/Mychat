import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// فتح قاعدة SQLite في خيط منفصل. للاختبارات استخدم NativeDatabase.memory().
LazyDatabase openAppDatabase() => LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      return NativeDatabase.createInBackground(File(p.join(dir.path, 'mychat.sqlite')));
    });
