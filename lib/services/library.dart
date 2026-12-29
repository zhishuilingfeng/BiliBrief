import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/models.dart';

class Shelf {
  Shelf(this.folder);
  final Directory folder;
  int unreadable = 0;
  File _file(String id) {
    if (!RegExp(r'^\d{12,20}$').hasMatch(id)) {
      throw const BriefError('无效的笔记编号。');
    }
    return File(p.join(folder.path, '$id.json'));
  }

  Future<void> save(Note note) async {
    await folder.create(recursive: true);
    final target = _file(note.id);
    final staged = File('${target.path}.tmp');
    await staged.writeAsString(note.encode(), encoding: utf8, flush: true);
    await staged.rename(target.path);
  }

  Future<List<Note>> read() async {
    final entries = <Note>[];
    unreadable = 0;
    if (!await folder.exists()) return entries;
    await for (final item in folder.list(followLinks: false)) {
      if (item is! File || !item.path.endsWith('.json')) continue;
      try {
        if (await item.length() > 16 * 1024 * 1024) {
          throw const FormatException();
        }
        final note = Note.decode(await item.readAsString());
        if (_file(note.id).path != item.path) throw const FormatException();
        entries.add(note);
      } on Object {
        unreadable++;
      }
    }
    entries.sort((a, b) => b.created.compareTo(a.created));
    return entries;
  }

  Future<void> delete(Note note) async {
    final f = _file(note.id);
    if (await f.exists()) await f.delete();
  }
}
