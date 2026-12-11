import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Real photographs of the places, from Wikimedia Commons (free licences).
/// Each is downloaded once, when there is internet, and kept on the phone;
/// until then, and for places without a photo, the drawn illustration shows.
class RoutePhoto {
  const RoutePhoto(this.file, this.author, this.license);

  /// The file name on Wikimedia Commons.
  final String file;
  final String author;
  final String license;

  String get pageUrl => 'https://commons.wikimedia.org/wiki/File:$file';

  /// A 960 px wide copy, made by Wikimedia.
  Uri get downloadUrl => Uri.parse(
      'https://commons.wikimedia.org/wiki/Special:FilePath/${Uri.encodeComponent(file)}?width=960');

  String get credit => '© $author · $license · Wikimedia Commons';
}

/// Konorchek has no free photo yet: it keeps the illustration.
const Map<String, RoutePhoto> routePhotos = {
  'ala_archa': RoutePhoto(
      'Kyrgyzstan_Ala_Archa_National_Park_03.jpg', 'Vitaliknyc', 'CC BY 3.0'),
  'ala_kul': RoutePhoto('Ala-Köl.jpg', 'Ondřej Žváček', 'CC BY 2.5'),
  'altyn_arashan': RoutePhoto('Altyn_Arashan_resort,_Kyrgyzstan_2.jpg',
      'Adam Harangozó', 'CC BY-SA 4.0'),
  'kel_suu': RoutePhoto('Kol-Suu.jpg', 'Wikimedia Commons', 'see file page'),
  'son_kul': RoutePhoto('Song-Kul_2015_02.jpg', 'Thomas Holbach', 'CC BY 4.0'),
  'sary_chelek':
      RoutePhoto('Sary_Chelek_Lake.jpg', 'Kondephy', 'CC BY-SA 4.0'),
  'jeti_oguz': RoutePhoto('The_Seven_Bulls.jpg', 'Bernard Gagnon', 'CC0'),
  'tulpar_kul': RoutePhoto(
      'Camp_next_to_Tulpar_Kol_Lake.jpg', 'Kondephy', 'CC BY-SA 4.0'),
};

/// False in widget tests: no network there.
final routePhotosEnabledProvider = Provider<bool>((ref) => true);

/// Wikimedia asks every program to say who it is.
const _headers = {
  'User-Agent': 'SafeToo/0.6 (mountain safety app for Kyrgyzstan; hackathon MVP)',
};

const _maxBytes = 4 * 1024 * 1024;

/// The photo file on the phone, downloading it first if needed; null when
/// there is no photo or it cannot be had now.
final routePhotoFileProvider =
    FutureProvider.autoDispose.family<File?, String>((ref, routeId) async {
  final photo = routePhotos[routeId];
  if (photo == null || !ref.watch(routePhotosEnabledProvider)) return null;
  final folder = Directory(p.join(await getDatabasesPath(), 'route_photos'));
  final file = File(p.join(folder.path, '$routeId.jpg'));
  if (await file.exists() && await file.length() > 0) return file;
  try {
    final r = await http
        .get(photo.downloadUrl, headers: _headers)
        .timeout(const Duration(seconds: 25));
    final type = r.headers['content-type'] ?? '';
    if (r.statusCode != 200 ||
        !type.startsWith('image/') ||
        r.bodyBytes.isEmpty ||
        r.bodyBytes.length > _maxBytes) {
      debugPrint('Route photo $routeId: ${r.statusCode} $type');
      return null;
    }
    await folder.create(recursive: true);
    // Written next to it first, so that a broken download is never used.
    final part = File('${file.path}.part');
    await part.writeAsBytes(r.bodyBytes, flush: true);
    await part.rename(file.path);
    return file;
  } catch (e) {
    debugPrint('Route photo $routeId: $e');
    return null;
  }
});
