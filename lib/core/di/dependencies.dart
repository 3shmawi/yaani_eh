import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaani_eh/core/backend/backend.dart';
import 'package:yaani_eh/core/review/review_prompt.dart';
import 'package:yaani_eh/features/catalog_sync/data/datasources/catalog_database.dart';
import 'package:yaani_eh/features/catalog_sync/data/datasources/catalog_local_data_source.dart';
import 'package:yaani_eh/features/catalog_sync/data/datasources/catalog_remote_data_source.dart';
import 'package:yaani_eh/features/catalog_sync/data/repositories/catalog_repository_impl.dart';
import 'package:yaani_eh/features/catalog_sync/domain/repositories/catalog_repository.dart';
import 'package:yaani_eh/features/favorites/data/datasources/favorites_database.dart';
import 'package:yaani_eh/features/favorites/data/repositories/favorites_repository_impl.dart';
import 'package:yaani_eh/features/favorites/domain/repositories/favorites_repository.dart';
import 'package:yaani_eh/features/menu_scan/data/datasources/text_recognition_channel.dart';
import 'package:yaani_eh/features/menu_scan/data/repositories/menu_photos_impl.dart';
import 'package:yaani_eh/features/menu_scan/data/repositories/text_recognizer_impl.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/menu_photos.dart';
import 'package:yaani_eh/features/menu_scan/domain/repositories/text_recognizer.dart';
import 'package:yaani_eh/features/pronunciation/data/datasources/audio_cache.dart';
import 'package:yaani_eh/features/pronunciation/data/datasources/just_audio_clip_player.dart';
import 'package:yaani_eh/features/pronunciation/data/repositories/pronunciation_repository_impl.dart';
import 'package:yaani_eh/features/pronunciation/domain/repositories/pronunciation_repository.dart';
import 'package:yaani_eh/features/settings/data/repositories/shared_prefs_settings_repository.dart';
import 'package:yaani_eh/features/settings/domain/repositories/settings_repository.dart';
import 'package:yaani_eh/features/welcome/data/repositories/shared_prefs_welcome_repository.dart';
import 'package:yaani_eh/features/welcome/domain/repositories/welcome_repository.dart';

/// Composition root: the only place that knows which implementation backs
/// each domain interface. Add new repositories / services here.
abstract final class Dependencies {
  static late SettingsRepository settingsRepository;
  static late CatalogRepository catalogRepository;
  static late PronunciationRepository pronunciationRepository;
  static late ClipPlayer clipPlayer;
  static late FavoritesRepository favoritesRepository;
  static late WelcomeRepository welcomeRepository;
  static late MenuPhotos menuPhotos;
  static late TextRecognizer textRecognizer;

  /// "Now" for date-based content (the item of the day). Real time unless
  /// [DependencyOverrides.today] fixes it, so demos show the same day.
  static DateTime Function() clock = DateTime.now;

  static Future<void> init([DependencyOverrides? overrides]) async {
    final today = overrides?.today;
    clock = today == null ? DateTime.now : () => today;
    final prefs = await SharedPreferences.getInstance();
    settingsRepository = SharedPrefsSettingsRepository(prefs);
    welcomeRepository =
        overrides?.welcomeRepository ?? SharedPrefsWelcomeRepository(prefs);
    catalogRepository = CatalogRepositoryImpl(
      overrides?.catalogRemote ??
          (Backend.isConfigured
              ? SupabaseCatalogRemote(Backend.client)
              : const UnconfiguredCatalogRemote()),
      CatalogLocalDataSource(overrides?.catalogDatabase ?? CatalogDatabase()),
      pageSize: overrides?.catalogPageSize ?? 100,
    );
    pronunciationRepository =
        overrides?.pronunciationRepository ??
        PronunciationRepositoryImpl(AudioCache.instance);
    clipPlayer = overrides?.clipPlayer ?? JustAudioClipPlayer();
    favoritesRepository = FavoritesRepositoryImpl(
      overrides?.favoritesDatabase ?? FavoritesDatabase(),
    );
    menuPhotos = overrides?.menuPhotos ?? MenuPhotosImpl();
    textRecognizer =
        overrides?.textRecognizer ??
        const TextRecognizerImpl(TextRecognitionChannel());
    await ReviewPrompt.recordLaunch(prefs);
  }
}

/// Swaps real services for fakes in integration tests and demos.
@immutable
class DependencyOverrides {
  const new({
    this.catalogRemote,
    this.catalogDatabase,
    this.catalogPageSize,
    this.pronunciationRepository,
    this.clipPlayer,
    this.favoritesDatabase,
    this.welcomeRepository,
    this.today,
    this.menuPhotos,
    this.textRecognizer,
  });

  final CatalogRemoteDataSource? catalogRemote;

  /// e.g. `CatalogDatabase(NativeDatabase.memory())` for a fresh install.
  final CatalogDatabase? catalogDatabase;

  /// Smaller pages make the first-download progress visible in a demo.
  final int? catalogPageSize;

  /// Clips without Supabase (CI) and a player that doesn't need speakers.
  final PronunciationRepository? pronunciationRepository;
  final ClipPlayer? clipPlayer;

  /// e.g. `FavoritesDatabase(NativeDatabase.memory())`: nothing saved yet.
  final FavoritesDatabase? favoritesDatabase;

  /// Whether the first-open welcome was seen: demos skip it, except the
  /// welcome's own.
  final WelcomeRepository? welcomeRepository;

  /// A fixed "today": the item of the day depends on the date, so demos
  /// and integration tests pin it to a day whose drink has a clip.
  final DateTime? today;

  /// A menu photo without a camera, and its text without reading it: the
  /// menu scanner's demo runs on a simulator.
  final MenuPhotos? menuPhotos;
  final TextRecognizer? textRecognizer;
}
