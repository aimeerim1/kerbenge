/// SQLite schema, version 2.
///
/// Phase 1 reads and writes: app_settings, tourist_profiles,
/// emergency_contacts, equipment, weather_cache, risk_assessments,
/// safety_packages, offline_maps, sos_messages.
/// The other tables are created now so that Phase 2-3 need no migration.
library;

const int schemaVersion = 4;


/// Changes since version 1.
/// SafeMesh messages. The delivery status is kept here, never sent.
const List<String> schemaV3 = [
  '''
CREATE TABLE mesh_messages (
  message_id TEXT PRIMARY KEY,
  sender_id TEXT NOT NULL,
  sender_name TEXT NOT NULL,
  message_type TEXT NOT NULL,
  message_text TEXT NOT NULL,
  latitude REAL,
  longitude REAL,
  location_accuracy REAL,
  location_timestamp INTEGER,
  timestamp INTEGER NOT NULL,
  is_test_message INTEGER NOT NULL,
  hop_count INTEGER NOT NULL,
  expiration_time INTEGER NOT NULL,
  incoming INTEGER NOT NULL,
  delivery_status TEXT NOT NULL
)''',
  'CREATE INDEX mesh_messages_time ON mesh_messages(timestamp)',
];

const List<String> schemaV2 = [
  'ALTER TABLE bookings ADD COLUMN trip_date INTEGER',
];

const List<String> schemaV1 = [
  'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  'CREATE TABLE users (id INTEGER PRIMARY KEY, remote_id TEXT, created_at INTEGER NOT NULL)',
  '''
CREATE TABLE tourist_profiles (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  age INTEGER,
  experience TEXT NOT NULL,
  fitness TEXT NOT NULL,
  altitude TEXT NOT NULL,
  has_guide INTEGER NOT NULL,
  group_size INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''',
  'CREATE TABLE emergency_contacts (id INTEGER PRIMARY KEY, name TEXT NOT NULL, phone TEXT NOT NULL)',
  'CREATE TABLE equipment (id TEXT PRIMARY KEY, owned INTEGER NOT NULL)',
  'CREATE TABLE routes (id TEXT PRIMARY KEY, payload TEXT NOT NULL, updated_at INTEGER NOT NULL)',
  '''
CREATE TABLE route_points (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  route_id TEXT NOT NULL REFERENCES routes(id) ON DELETE CASCADE,
  seq INTEGER NOT NULL,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  elevation REAL
)''',
  'CREATE TABLE weather_cache (route_id TEXT PRIMARY KEY, payload TEXT NOT NULL, fetched_at INTEGER NOT NULL)',
  '''
CREATE TABLE risk_assessments (
  route_id TEXT PRIMARY KEY,
  score INTEGER NOT NULL,
  level TEXT NOT NULL,
  created_at INTEGER NOT NULL
)''',
  '''
CREATE TABLE trips (
  id TEXT PRIMARY KEY,
  route_id TEXT NOT NULL,
  started_at INTEGER NOT NULL,
  finished_at INTEGER,
  distance_m REAL NOT NULL DEFAULT 0
)''',
  '''
CREATE TABLE gps_locations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  altitude REAL,
  accuracy REAL,
  recorded_at INTEGER NOT NULL
)''',
  '''
CREATE TABLE sos_messages (
  message_id TEXT PRIMARY KEY,
  sender_id TEXT NOT NULL,
  latitude REAL,
  longitude REAL,
  accuracy REAL,
  timestamp INTEGER NOT NULL,
  message_type TEXT NOT NULL,
  message_text TEXT NOT NULL,
  delivery_status TEXT NOT NULL,
  hop_count INTEGER NOT NULL DEFAULT 0,
  expiration_time INTEGER NOT NULL
)''',
  '''
CREATE TABLE hazard_reports (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL,
  description TEXT NOT NULL,
  photo_path TEXT,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  created_at INTEGER NOT NULL,
  verification_status TEXT NOT NULL
)''',
  'CREATE TABLE service_providers (id TEXT PRIMARY KEY, name TEXT NOT NULL, is_demo INTEGER NOT NULL)',
  '''
CREATE TABLE services (
  id TEXT PRIMARY KEY,
  provider_id TEXT NOT NULL REFERENCES service_providers(id),
  payload TEXT NOT NULL,
  price_som INTEGER NOT NULL
)''',
  '''
CREATE TABLE bookings (
  id TEXT PRIMARY KEY,
  service_id TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL
)''',
  '''
CREATE TABLE safety_packages (
  route_id TEXT PRIMARY KEY,
  service_ids TEXT NOT NULL,
  total_som INTEGER NOT NULL,
  commission_som INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''',
  '''
CREATE TABLE offline_maps (
  route_id TEXT PRIMARY KEY,
  region_id INTEGER NOT NULL,
  downloaded_at INTEGER NOT NULL
)''',
  '''
CREATE TABLE sync_queue (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  entity TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  payload TEXT NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  UNIQUE(entity, entity_id)
)''',
];

/// SafeCrowd with server sync. The verification status (what the community
/// and the moderator say) and the sync status (whether the server has it)
/// are separate columns. Reports from version 2 are kept as local, pending.
const List<String> schemaV4 = [
  '''
CREATE TABLE crowd_hazards (
  report_id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  route_id TEXT,
  category TEXT NOT NULL,
  severity TEXT NOT NULL,
  description TEXT NOT NULL,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  location_accuracy REAL,
  photo_path TEXT,
  photo_url TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  verification_status TEXT NOT NULL,
  confirmation_count INTEGER NOT NULL DEFAULT 0,
  sync_status TEXT NOT NULL,
  sync_error TEXT,
  is_mine INTEGER NOT NULL DEFAULT 0,
  my_vote TEXT,
  vote_sync TEXT NOT NULL DEFAULT 'SYNCED',
  is_demo INTEGER NOT NULL DEFAULT 0
)''',
  'CREATE INDEX crowd_hazards_place ON crowd_hazards(latitude, longitude)',
  '''
INSERT OR IGNORE INTO crowd_hazards (report_id, user_id, category, severity,
  description, latitude, longitude, photo_path, created_at, updated_at,
  verification_status, sync_status, is_mine)
SELECT id, 'local', UPPER(type), 'MEDIUM', description, latitude, longitude,
  photo_path, created_at, created_at, 'UNVERIFIED', 'PENDING', 1
FROM hazard_reports''',
];
