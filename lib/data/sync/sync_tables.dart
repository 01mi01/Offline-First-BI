import '../../models/default_records.dart';

enum GlobalIdSource { random, name, pair }

class SyncItems {
  final String table;
  final String parentKey;
  final Map<String, String> refs;

  const SyncItems({
    required this.table,
    required this.parentKey,
    required this.refs,
  });
}

class SyncTable {
  final String name;
  final Map<String, String> refs;
  final GlobalIdSource idSource;
  final List<String> pairKey;
  final List<String> uniqueText;
  final String? defaultName;
  final bool hasImage;
  final bool appendOnly;
  final SyncItems? items;
  final String? pushFunction;
  final String? pushArgument;

  const SyncTable(
    this.name, {
    this.refs = const {},
    this.idSource = GlobalIdSource.random,
    this.pairKey = const [],
    this.uniqueText = const [],
    this.defaultName,
    this.hasImage = false,
    this.appendOnly = false,
    this.items,
    this.pushFunction,
    this.pushArgument,
  });
}

const List<SyncTable> syncTables = [
  SyncTable('users', uniqueText: ['username', 'email']),
  SyncTable('roles', idSource: GlobalIdSource.name, uniqueText: ['name']),
  SyncTable(
    'user_roles',
    refs: {'user_id': 'users', 'role_id': 'roles'},
    idSource: GlobalIdSource.pair,
    pairKey: ['user_id'],
  ),
  SyncTable('modules', idSource: GlobalIdSource.name, uniqueText: ['name']),
  SyncTable(
    'module_permissions',
    refs: {'user_id': 'users', 'module_id': 'modules'},
    idSource: GlobalIdSource.pair,
    pairKey: ['user_id', 'module_id'],
  ),
  SyncTable(
    'categories',
    uniqueText: ['name'],
    defaultName: DefaultRecords.category,
    hasImage: true,
  ),
  SyncTable('units', idSource: GlobalIdSource.name, uniqueText: ['name']),
  SyncTable(
    'products',
    refs: {'category_id': 'categories'},
    uniqueText: ['name'],
    hasImage: true,
  ),
  SyncTable('materials', refs: {'unit_id': 'units'}),
  SyncTable(
    'product_materials',
    refs: {'product_id': 'products', 'material_id': 'materials'},
    idSource: GlobalIdSource.pair,
    pairKey: ['product_id', 'material_id'],
  ),
  SyncTable('locations'),
  SyncTable('suppliers', defaultName: DefaultRecords.supplier),
  SyncTable('clients', defaultName: DefaultRecords.client),
  SyncTable('events', refs: {'location_id': 'locations'}),
  SyncTable(
    'sales',
    refs: {
      'client_id': 'clients',
      'location_id': 'locations',
      'event_id': 'events',
    },
    items: SyncItems(
      table: 'sale_items',
      parentKey: 'sale_id',
      refs: {'product_id': 'products'},
    ),
    pushFunction: 'sync_push_sale',
    pushArgument: 'p_sale',
  ),
  SyncTable(
    'purchases',
    refs: {
      'supplier_id': 'suppliers',
      'location_id': 'locations',
      'event_id': 'events',
    },
    items: SyncItems(
      table: 'purchase_items',
      parentKey: 'purchase_id',
      refs: {'material_id': 'materials'},
    ),
    pushFunction: 'sync_push_purchase',
    pushArgument: 'p_purchase',
  ),
  SyncTable('audit_logs', refs: {'user_id': 'users'}, appendOnly: true),
];

List<String> get syncedTableNames => [
  for (final table in syncTables) ...[
    table.name,
    if (table.items != null) table.items!.table,
  ],
];

const Set<String> localOnlyColumns = {
  'id',
  'sincronizado',
  'supabase_id',
  'image',
};
