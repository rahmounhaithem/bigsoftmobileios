// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'suppliers_database.dart';

// ignore_for_file: type=lint
class $SuppliersTable extends Suppliers
    with TableInfo<$SuppliersTable, Supplier> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SuppliersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _phoneMeta = const VerificationMeta('phone');
  @override
  late final GeneratedColumn<String> phone = GeneratedColumn<String>(
    'phone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _synchroMeta = const VerificationMeta(
    'synchro',
  );
  @override
  late final GeneratedColumn<String> synchro = GeneratedColumn<String>(
    'synchro',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isDeletedMeta = const VerificationMeta(
    'isDeleted',
  );
  @override
  late final GeneratedColumn<bool> isDeleted = GeneratedColumn<bool>(
    'is_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _rcMeta = const VerificationMeta('rc');
  @override
  late final GeneratedColumn<String> rc = GeneratedColumn<String>(
    'rc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nifMeta = const VerificationMeta('nif');
  @override
  late final GeneratedColumn<String> nif = GeneratedColumn<String>(
    'nif',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _aiMeta = const VerificationMeta('ai');
  @override
  late final GeneratedColumn<String> ai = GeneratedColumn<String>(
    'ai',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ribMeta = const VerificationMeta('rib');
  @override
  late final GeneratedColumn<String> rib = GeneratedColumn<String>(
    'rib',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalAmountsMeta = const VerificationMeta(
    'totalAmounts',
  );
  @override
  late final GeneratedColumn<double> totalAmounts = GeneratedColumn<double>(
    'total_amounts',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _debtMeta = const VerificationMeta('debt');
  @override
  late final GeneratedColumn<double> debt = GeneratedColumn<double>(
    'debt',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _paidMeta = const VerificationMeta('paid');
  @override
  late final GeneratedColumn<double> paid = GeneratedColumn<double>(
    'paid',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _invoicePrefixMeta = const VerificationMeta(
    'invoicePrefix',
  );
  @override
  late final GeneratedColumn<String> invoicePrefix = GeneratedColumn<String>(
    'invoice_prefix',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncIdMeta = const VerificationMeta('syncId');
  @override
  late final GeneratedColumn<String> syncId = GeneratedColumn<String>(
    'sync_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    phone,
    address,
    synchro,
    isDeleted,
    rc,
    nif,
    ai,
    rib,
    totalAmounts,
    debt,
    paid,
    invoicePrefix,
    updatedAt,
    syncId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'suppliers';
  @override
  VerificationContext validateIntegrity(
    Insertable<Supplier> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('phone')) {
      context.handle(
        _phoneMeta,
        phone.isAcceptableOrUnknown(data['phone']!, _phoneMeta),
      );
    }
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    }
    if (data.containsKey('synchro')) {
      context.handle(
        _synchroMeta,
        synchro.isAcceptableOrUnknown(data['synchro']!, _synchroMeta),
      );
    }
    if (data.containsKey('is_deleted')) {
      context.handle(
        _isDeletedMeta,
        isDeleted.isAcceptableOrUnknown(data['is_deleted']!, _isDeletedMeta),
      );
    }
    if (data.containsKey('rc')) {
      context.handle(_rcMeta, rc.isAcceptableOrUnknown(data['rc']!, _rcMeta));
    }
    if (data.containsKey('nif')) {
      context.handle(
        _nifMeta,
        nif.isAcceptableOrUnknown(data['nif']!, _nifMeta),
      );
    }
    if (data.containsKey('ai')) {
      context.handle(_aiMeta, ai.isAcceptableOrUnknown(data['ai']!, _aiMeta));
    }
    if (data.containsKey('rib')) {
      context.handle(
        _ribMeta,
        rib.isAcceptableOrUnknown(data['rib']!, _ribMeta),
      );
    }
    if (data.containsKey('total_amounts')) {
      context.handle(
        _totalAmountsMeta,
        totalAmounts.isAcceptableOrUnknown(
          data['total_amounts']!,
          _totalAmountsMeta,
        ),
      );
    }
    if (data.containsKey('debt')) {
      context.handle(
        _debtMeta,
        debt.isAcceptableOrUnknown(data['debt']!, _debtMeta),
      );
    }
    if (data.containsKey('paid')) {
      context.handle(
        _paidMeta,
        paid.isAcceptableOrUnknown(data['paid']!, _paidMeta),
      );
    }
    if (data.containsKey('invoice_prefix')) {
      context.handle(
        _invoicePrefixMeta,
        invoicePrefix.isAcceptableOrUnknown(
          data['invoice_prefix']!,
          _invoicePrefixMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('sync_id')) {
      context.handle(
        _syncIdMeta,
        syncId.isAcceptableOrUnknown(data['sync_id']!, _syncIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Supplier map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Supplier(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      phone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone'],
      ),
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      ),
      synchro: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synchro'],
      ),
      isDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_deleted'],
      )!,
      rc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rc'],
      ),
      nif: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nif'],
      ),
      ai: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ai'],
      ),
      rib: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rib'],
      ),
      totalAmounts: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}total_amounts'],
      )!,
      debt: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}debt'],
      )!,
      paid: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}paid'],
      )!,
      invoicePrefix: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}invoice_prefix'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      ),
      syncId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_id'],
      ),
    );
  }

  @override
  $SuppliersTable createAlias(String alias) {
    return $SuppliersTable(attachedDatabase, alias);
  }
}

class Supplier extends DataClass implements Insertable<Supplier> {
  final int id;
  final String name;
  final String? phone;
  final String? address;
  final String? synchro;
  final bool isDeleted;
  final String? rc;
  final String? nif;
  final String? ai;
  final String? rib;
  final double totalAmounts;
  final double debt;
  final double paid;
  final String? invoicePrefix;
  final DateTime? updatedAt;
  final String? syncId;
  const Supplier({
    required this.id,
    required this.name,
    this.phone,
    this.address,
    this.synchro,
    required this.isDeleted,
    this.rc,
    this.nif,
    this.ai,
    this.rib,
    required this.totalAmounts,
    required this.debt,
    required this.paid,
    this.invoicePrefix,
    this.updatedAt,
    this.syncId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || phone != null) {
      map['phone'] = Variable<String>(phone);
    }
    if (!nullToAbsent || address != null) {
      map['address'] = Variable<String>(address);
    }
    if (!nullToAbsent || synchro != null) {
      map['synchro'] = Variable<String>(synchro);
    }
    map['is_deleted'] = Variable<bool>(isDeleted);
    if (!nullToAbsent || rc != null) {
      map['rc'] = Variable<String>(rc);
    }
    if (!nullToAbsent || nif != null) {
      map['nif'] = Variable<String>(nif);
    }
    if (!nullToAbsent || ai != null) {
      map['ai'] = Variable<String>(ai);
    }
    if (!nullToAbsent || rib != null) {
      map['rib'] = Variable<String>(rib);
    }
    map['total_amounts'] = Variable<double>(totalAmounts);
    map['debt'] = Variable<double>(debt);
    map['paid'] = Variable<double>(paid);
    if (!nullToAbsent || invoicePrefix != null) {
      map['invoice_prefix'] = Variable<String>(invoicePrefix);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<DateTime>(updatedAt);
    }
    if (!nullToAbsent || syncId != null) {
      map['sync_id'] = Variable<String>(syncId);
    }
    return map;
  }

  SuppliersCompanion toCompanion(bool nullToAbsent) {
    return SuppliersCompanion(
      id: Value(id),
      name: Value(name),
      phone: phone == null && nullToAbsent
          ? const Value.absent()
          : Value(phone),
      address: address == null && nullToAbsent
          ? const Value.absent()
          : Value(address),
      synchro: synchro == null && nullToAbsent
          ? const Value.absent()
          : Value(synchro),
      isDeleted: Value(isDeleted),
      rc: rc == null && nullToAbsent ? const Value.absent() : Value(rc),
      nif: nif == null && nullToAbsent ? const Value.absent() : Value(nif),
      ai: ai == null && nullToAbsent ? const Value.absent() : Value(ai),
      rib: rib == null && nullToAbsent ? const Value.absent() : Value(rib),
      totalAmounts: Value(totalAmounts),
      debt: Value(debt),
      paid: Value(paid),
      invoicePrefix: invoicePrefix == null && nullToAbsent
          ? const Value.absent()
          : Value(invoicePrefix),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
      syncId: syncId == null && nullToAbsent
          ? const Value.absent()
          : Value(syncId),
    );
  }

  factory Supplier.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Supplier(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      phone: serializer.fromJson<String?>(json['phone']),
      address: serializer.fromJson<String?>(json['address']),
      synchro: serializer.fromJson<String?>(json['synchro']),
      isDeleted: serializer.fromJson<bool>(json['isDeleted']),
      rc: serializer.fromJson<String?>(json['rc']),
      nif: serializer.fromJson<String?>(json['nif']),
      ai: serializer.fromJson<String?>(json['ai']),
      rib: serializer.fromJson<String?>(json['rib']),
      totalAmounts: serializer.fromJson<double>(json['totalAmounts']),
      debt: serializer.fromJson<double>(json['debt']),
      paid: serializer.fromJson<double>(json['paid']),
      invoicePrefix: serializer.fromJson<String?>(json['invoicePrefix']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
      syncId: serializer.fromJson<String?>(json['syncId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'phone': serializer.toJson<String?>(phone),
      'address': serializer.toJson<String?>(address),
      'synchro': serializer.toJson<String?>(synchro),
      'isDeleted': serializer.toJson<bool>(isDeleted),
      'rc': serializer.toJson<String?>(rc),
      'nif': serializer.toJson<String?>(nif),
      'ai': serializer.toJson<String?>(ai),
      'rib': serializer.toJson<String?>(rib),
      'totalAmounts': serializer.toJson<double>(totalAmounts),
      'debt': serializer.toJson<double>(debt),
      'paid': serializer.toJson<double>(paid),
      'invoicePrefix': serializer.toJson<String?>(invoicePrefix),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
      'syncId': serializer.toJson<String?>(syncId),
    };
  }

  Supplier copyWith({
    int? id,
    String? name,
    Value<String?> phone = const Value.absent(),
    Value<String?> address = const Value.absent(),
    Value<String?> synchro = const Value.absent(),
    bool? isDeleted,
    Value<String?> rc = const Value.absent(),
    Value<String?> nif = const Value.absent(),
    Value<String?> ai = const Value.absent(),
    Value<String?> rib = const Value.absent(),
    double? totalAmounts,
    double? debt,
    double? paid,
    Value<String?> invoicePrefix = const Value.absent(),
    Value<DateTime?> updatedAt = const Value.absent(),
    Value<String?> syncId = const Value.absent(),
  }) => Supplier(
    id: id ?? this.id,
    name: name ?? this.name,
    phone: phone.present ? phone.value : this.phone,
    address: address.present ? address.value : this.address,
    synchro: synchro.present ? synchro.value : this.synchro,
    isDeleted: isDeleted ?? this.isDeleted,
    rc: rc.present ? rc.value : this.rc,
    nif: nif.present ? nif.value : this.nif,
    ai: ai.present ? ai.value : this.ai,
    rib: rib.present ? rib.value : this.rib,
    totalAmounts: totalAmounts ?? this.totalAmounts,
    debt: debt ?? this.debt,
    paid: paid ?? this.paid,
    invoicePrefix: invoicePrefix.present
        ? invoicePrefix.value
        : this.invoicePrefix,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
    syncId: syncId.present ? syncId.value : this.syncId,
  );
  Supplier copyWithCompanion(SuppliersCompanion data) {
    return Supplier(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      phone: data.phone.present ? data.phone.value : this.phone,
      address: data.address.present ? data.address.value : this.address,
      synchro: data.synchro.present ? data.synchro.value : this.synchro,
      isDeleted: data.isDeleted.present ? data.isDeleted.value : this.isDeleted,
      rc: data.rc.present ? data.rc.value : this.rc,
      nif: data.nif.present ? data.nif.value : this.nif,
      ai: data.ai.present ? data.ai.value : this.ai,
      rib: data.rib.present ? data.rib.value : this.rib,
      totalAmounts: data.totalAmounts.present
          ? data.totalAmounts.value
          : this.totalAmounts,
      debt: data.debt.present ? data.debt.value : this.debt,
      paid: data.paid.present ? data.paid.value : this.paid,
      invoicePrefix: data.invoicePrefix.present
          ? data.invoicePrefix.value
          : this.invoicePrefix,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      syncId: data.syncId.present ? data.syncId.value : this.syncId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Supplier(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('phone: $phone, ')
          ..write('address: $address, ')
          ..write('synchro: $synchro, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rc: $rc, ')
          ..write('nif: $nif, ')
          ..write('ai: $ai, ')
          ..write('rib: $rib, ')
          ..write('totalAmounts: $totalAmounts, ')
          ..write('debt: $debt, ')
          ..write('paid: $paid, ')
          ..write('invoicePrefix: $invoicePrefix, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('syncId: $syncId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    phone,
    address,
    synchro,
    isDeleted,
    rc,
    nif,
    ai,
    rib,
    totalAmounts,
    debt,
    paid,
    invoicePrefix,
    updatedAt,
    syncId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Supplier &&
          other.id == this.id &&
          other.name == this.name &&
          other.phone == this.phone &&
          other.address == this.address &&
          other.synchro == this.synchro &&
          other.isDeleted == this.isDeleted &&
          other.rc == this.rc &&
          other.nif == this.nif &&
          other.ai == this.ai &&
          other.rib == this.rib &&
          other.totalAmounts == this.totalAmounts &&
          other.debt == this.debt &&
          other.paid == this.paid &&
          other.invoicePrefix == this.invoicePrefix &&
          other.updatedAt == this.updatedAt &&
          other.syncId == this.syncId);
}

class SuppliersCompanion extends UpdateCompanion<Supplier> {
  final Value<int> id;
  final Value<String> name;
  final Value<String?> phone;
  final Value<String?> address;
  final Value<String?> synchro;
  final Value<bool> isDeleted;
  final Value<String?> rc;
  final Value<String?> nif;
  final Value<String?> ai;
  final Value<String?> rib;
  final Value<double> totalAmounts;
  final Value<double> debt;
  final Value<double> paid;
  final Value<String?> invoicePrefix;
  final Value<DateTime?> updatedAt;
  final Value<String?> syncId;
  const SuppliersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.phone = const Value.absent(),
    this.address = const Value.absent(),
    this.synchro = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rc = const Value.absent(),
    this.nif = const Value.absent(),
    this.ai = const Value.absent(),
    this.rib = const Value.absent(),
    this.totalAmounts = const Value.absent(),
    this.debt = const Value.absent(),
    this.paid = const Value.absent(),
    this.invoicePrefix = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.syncId = const Value.absent(),
  });
  SuppliersCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.phone = const Value.absent(),
    this.address = const Value.absent(),
    this.synchro = const Value.absent(),
    this.isDeleted = const Value.absent(),
    this.rc = const Value.absent(),
    this.nif = const Value.absent(),
    this.ai = const Value.absent(),
    this.rib = const Value.absent(),
    this.totalAmounts = const Value.absent(),
    this.debt = const Value.absent(),
    this.paid = const Value.absent(),
    this.invoicePrefix = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.syncId = const Value.absent(),
  }) : name = Value(name);
  static Insertable<Supplier> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? phone,
    Expression<String>? address,
    Expression<String>? synchro,
    Expression<bool>? isDeleted,
    Expression<String>? rc,
    Expression<String>? nif,
    Expression<String>? ai,
    Expression<String>? rib,
    Expression<double>? totalAmounts,
    Expression<double>? debt,
    Expression<double>? paid,
    Expression<String>? invoicePrefix,
    Expression<DateTime>? updatedAt,
    Expression<String>? syncId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (phone != null) 'phone': phone,
      if (address != null) 'address': address,
      if (synchro != null) 'synchro': synchro,
      if (isDeleted != null) 'is_deleted': isDeleted,
      if (rc != null) 'rc': rc,
      if (nif != null) 'nif': nif,
      if (ai != null) 'ai': ai,
      if (rib != null) 'rib': rib,
      if (totalAmounts != null) 'total_amounts': totalAmounts,
      if (debt != null) 'debt': debt,
      if (paid != null) 'paid': paid,
      if (invoicePrefix != null) 'invoice_prefix': invoicePrefix,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (syncId != null) 'sync_id': syncId,
    });
  }

  SuppliersCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String?>? phone,
    Value<String?>? address,
    Value<String?>? synchro,
    Value<bool>? isDeleted,
    Value<String?>? rc,
    Value<String?>? nif,
    Value<String?>? ai,
    Value<String?>? rib,
    Value<double>? totalAmounts,
    Value<double>? debt,
    Value<double>? paid,
    Value<String?>? invoicePrefix,
    Value<DateTime?>? updatedAt,
    Value<String?>? syncId,
  }) {
    return SuppliersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      synchro: synchro ?? this.synchro,
      isDeleted: isDeleted ?? this.isDeleted,
      rc: rc ?? this.rc,
      nif: nif ?? this.nif,
      ai: ai ?? this.ai,
      rib: rib ?? this.rib,
      totalAmounts: totalAmounts ?? this.totalAmounts,
      debt: debt ?? this.debt,
      paid: paid ?? this.paid,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      updatedAt: updatedAt ?? this.updatedAt,
      syncId: syncId ?? this.syncId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (phone.present) {
      map['phone'] = Variable<String>(phone.value);
    }
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (synchro.present) {
      map['synchro'] = Variable<String>(synchro.value);
    }
    if (isDeleted.present) {
      map['is_deleted'] = Variable<bool>(isDeleted.value);
    }
    if (rc.present) {
      map['rc'] = Variable<String>(rc.value);
    }
    if (nif.present) {
      map['nif'] = Variable<String>(nif.value);
    }
    if (ai.present) {
      map['ai'] = Variable<String>(ai.value);
    }
    if (rib.present) {
      map['rib'] = Variable<String>(rib.value);
    }
    if (totalAmounts.present) {
      map['total_amounts'] = Variable<double>(totalAmounts.value);
    }
    if (debt.present) {
      map['debt'] = Variable<double>(debt.value);
    }
    if (paid.present) {
      map['paid'] = Variable<double>(paid.value);
    }
    if (invoicePrefix.present) {
      map['invoice_prefix'] = Variable<String>(invoicePrefix.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (syncId.present) {
      map['sync_id'] = Variable<String>(syncId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SuppliersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('phone: $phone, ')
          ..write('address: $address, ')
          ..write('synchro: $synchro, ')
          ..write('isDeleted: $isDeleted, ')
          ..write('rc: $rc, ')
          ..write('nif: $nif, ')
          ..write('ai: $ai, ')
          ..write('rib: $rib, ')
          ..write('totalAmounts: $totalAmounts, ')
          ..write('debt: $debt, ')
          ..write('paid: $paid, ')
          ..write('invoicePrefix: $invoicePrefix, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('syncId: $syncId')
          ..write(')'))
        .toString();
  }
}

abstract class _$SuppliersDatabase extends GeneratedDatabase {
  _$SuppliersDatabase(QueryExecutor e) : super(e);
  $SuppliersDatabaseManager get managers => $SuppliersDatabaseManager(this);
  late final $SuppliersTable suppliers = $SuppliersTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [suppliers];
}

typedef $$SuppliersTableCreateCompanionBuilder =
    SuppliersCompanion Function({
      Value<int> id,
      required String name,
      Value<String?> phone,
      Value<String?> address,
      Value<String?> synchro,
      Value<bool> isDeleted,
      Value<String?> rc,
      Value<String?> nif,
      Value<String?> ai,
      Value<String?> rib,
      Value<double> totalAmounts,
      Value<double> debt,
      Value<double> paid,
      Value<String?> invoicePrefix,
      Value<DateTime?> updatedAt,
      Value<String?> syncId,
    });
typedef $$SuppliersTableUpdateCompanionBuilder =
    SuppliersCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String?> phone,
      Value<String?> address,
      Value<String?> synchro,
      Value<bool> isDeleted,
      Value<String?> rc,
      Value<String?> nif,
      Value<String?> ai,
      Value<String?> rib,
      Value<double> totalAmounts,
      Value<double> debt,
      Value<double> paid,
      Value<String?> invoicePrefix,
      Value<DateTime?> updatedAt,
      Value<String?> syncId,
    });

class $$SuppliersTableFilterComposer
    extends Composer<_$SuppliersDatabase, $SuppliersTable> {
  $$SuppliersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get synchro => $composableBuilder(
    column: $table.synchro,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rc => $composableBuilder(
    column: $table.rc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nif => $composableBuilder(
    column: $table.nif,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ai => $composableBuilder(
    column: $table.ai,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rib => $composableBuilder(
    column: $table.rib,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get totalAmounts => $composableBuilder(
    column: $table.totalAmounts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get debt => $composableBuilder(
    column: $table.debt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get paid => $composableBuilder(
    column: $table.paid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get invoicePrefix => $composableBuilder(
    column: $table.invoicePrefix,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncId => $composableBuilder(
    column: $table.syncId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SuppliersTableOrderingComposer
    extends Composer<_$SuppliersDatabase, $SuppliersTable> {
  $$SuppliersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get synchro => $composableBuilder(
    column: $table.synchro,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDeleted => $composableBuilder(
    column: $table.isDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rc => $composableBuilder(
    column: $table.rc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nif => $composableBuilder(
    column: $table.nif,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ai => $composableBuilder(
    column: $table.ai,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rib => $composableBuilder(
    column: $table.rib,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get totalAmounts => $composableBuilder(
    column: $table.totalAmounts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get debt => $composableBuilder(
    column: $table.debt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get paid => $composableBuilder(
    column: $table.paid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get invoicePrefix => $composableBuilder(
    column: $table.invoicePrefix,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncId => $composableBuilder(
    column: $table.syncId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SuppliersTableAnnotationComposer
    extends Composer<_$SuppliersDatabase, $SuppliersTable> {
  $$SuppliersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get phone =>
      $composableBuilder(column: $table.phone, builder: (column) => column);

  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<String> get synchro =>
      $composableBuilder(column: $table.synchro, builder: (column) => column);

  GeneratedColumn<bool> get isDeleted =>
      $composableBuilder(column: $table.isDeleted, builder: (column) => column);

  GeneratedColumn<String> get rc =>
      $composableBuilder(column: $table.rc, builder: (column) => column);

  GeneratedColumn<String> get nif =>
      $composableBuilder(column: $table.nif, builder: (column) => column);

  GeneratedColumn<String> get ai =>
      $composableBuilder(column: $table.ai, builder: (column) => column);

  GeneratedColumn<String> get rib =>
      $composableBuilder(column: $table.rib, builder: (column) => column);

  GeneratedColumn<double> get totalAmounts => $composableBuilder(
    column: $table.totalAmounts,
    builder: (column) => column,
  );

  GeneratedColumn<double> get debt =>
      $composableBuilder(column: $table.debt, builder: (column) => column);

  GeneratedColumn<double> get paid =>
      $composableBuilder(column: $table.paid, builder: (column) => column);

  GeneratedColumn<String> get invoicePrefix => $composableBuilder(
    column: $table.invoicePrefix,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get syncId =>
      $composableBuilder(column: $table.syncId, builder: (column) => column);
}

class $$SuppliersTableTableManager
    extends
        RootTableManager<
          _$SuppliersDatabase,
          $SuppliersTable,
          Supplier,
          $$SuppliersTableFilterComposer,
          $$SuppliersTableOrderingComposer,
          $$SuppliersTableAnnotationComposer,
          $$SuppliersTableCreateCompanionBuilder,
          $$SuppliersTableUpdateCompanionBuilder,
          (
            Supplier,
            BaseReferences<_$SuppliersDatabase, $SuppliersTable, Supplier>,
          ),
          Supplier,
          PrefetchHooks Function()
        > {
  $$SuppliersTableTableManager(_$SuppliersDatabase db, $SuppliersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SuppliersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SuppliersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SuppliersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> phone = const Value.absent(),
                Value<String?> address = const Value.absent(),
                Value<String?> synchro = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String?> rc = const Value.absent(),
                Value<String?> nif = const Value.absent(),
                Value<String?> ai = const Value.absent(),
                Value<String?> rib = const Value.absent(),
                Value<double> totalAmounts = const Value.absent(),
                Value<double> debt = const Value.absent(),
                Value<double> paid = const Value.absent(),
                Value<String?> invoicePrefix = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> syncId = const Value.absent(),
              }) => SuppliersCompanion(
                id: id,
                name: name,
                phone: phone,
                address: address,
                synchro: synchro,
                isDeleted: isDeleted,
                rc: rc,
                nif: nif,
                ai: ai,
                rib: rib,
                totalAmounts: totalAmounts,
                debt: debt,
                paid: paid,
                invoicePrefix: invoicePrefix,
                updatedAt: updatedAt,
                syncId: syncId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<String?> phone = const Value.absent(),
                Value<String?> address = const Value.absent(),
                Value<String?> synchro = const Value.absent(),
                Value<bool> isDeleted = const Value.absent(),
                Value<String?> rc = const Value.absent(),
                Value<String?> nif = const Value.absent(),
                Value<String?> ai = const Value.absent(),
                Value<String?> rib = const Value.absent(),
                Value<double> totalAmounts = const Value.absent(),
                Value<double> debt = const Value.absent(),
                Value<double> paid = const Value.absent(),
                Value<String?> invoicePrefix = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<String?> syncId = const Value.absent(),
              }) => SuppliersCompanion.insert(
                id: id,
                name: name,
                phone: phone,
                address: address,
                synchro: synchro,
                isDeleted: isDeleted,
                rc: rc,
                nif: nif,
                ai: ai,
                rib: rib,
                totalAmounts: totalAmounts,
                debt: debt,
                paid: paid,
                invoicePrefix: invoicePrefix,
                updatedAt: updatedAt,
                syncId: syncId,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SuppliersTableProcessedTableManager =
    ProcessedTableManager<
      _$SuppliersDatabase,
      $SuppliersTable,
      Supplier,
      $$SuppliersTableFilterComposer,
      $$SuppliersTableOrderingComposer,
      $$SuppliersTableAnnotationComposer,
      $$SuppliersTableCreateCompanionBuilder,
      $$SuppliersTableUpdateCompanionBuilder,
      (
        Supplier,
        BaseReferences<_$SuppliersDatabase, $SuppliersTable, Supplier>,
      ),
      Supplier,
      PrefetchHooks Function()
    >;

class $SuppliersDatabaseManager {
  final _$SuppliersDatabase _db;
  $SuppliersDatabaseManager(this._db);
  $$SuppliersTableTableManager get suppliers =>
      $$SuppliersTableTableManager(_db, _db.suppliers);
}
