// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'hive_adapters.dart';

// **************************************************************************
// AdaptersGenerator
// **************************************************************************

class RoleAdapter extends TypeAdapter<Role> {
  @override
  final typeId = 0;

  @override
  Role read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return Role.nurse;
      case 1:
        return Role.radiologyTech;
      default:
        return Role.nurse;
    }
  }

  @override
  void write(BinaryWriter writer, Role obj) {
    switch (obj) {
      case Role.nurse:
        writer.writeByte(0);
      case Role.radiologyTech:
        writer.writeByte(1);
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoleAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class PersonAdapter extends TypeAdapter<Person> {
  @override
  final typeId = 1;

  @override
  Person read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Person(
      id: fields[0] as String,
      name: fields[1] as String,
      role: fields[2] as Role,
      isActive: fields[3] == null ? true : fields[3] as bool,
      colorValue: (fields[4] as num?)?.toInt(),
      isChargeNurse: fields[5] == null ? false : fields[5] as bool,
      inactiveFrom: fields[6] as DateTime?,
      inactiveUntil: fields[7] as DateTime?,
      startDate: fields[8] as DateTime?,
      phone: fields[9] as String?,
      annualLeaveDays: (fields[10] as num?)?.toInt(),
      seniority: fields[11] == null
          ? Seniority.normal
          : fields[11] as Seniority,
    );
  }

  @override
  void write(BinaryWriter writer, Person obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.role)
      ..writeByte(3)
      ..write(obj.isActive)
      ..writeByte(4)
      ..write(obj.colorValue)
      ..writeByte(5)
      ..write(obj.isChargeNurse)
      ..writeByte(6)
      ..write(obj.inactiveFrom)
      ..writeByte(7)
      ..write(obj.inactiveUntil)
      ..writeByte(8)
      ..write(obj.startDate)
      ..writeByte(9)
      ..write(obj.phone)
      ..writeByte(10)
      ..write(obj.annualLeaveDays)
      ..writeByte(11)
      ..write(obj.seniority);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class HolidayAdapter extends TypeAdapter<Holiday> {
  @override
  final typeId = 2;

  @override
  Holiday read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Holiday(
      date: fields[0] as DateTime,
      name: fields[1] as String,
      isHalfDay: fields[2] == null ? false : fields[2] as bool,
      isPredefined: fields[3] == null ? false : fields[3] as bool,
      isReligious: fields[4] == null ? false : fields[4] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, Holiday obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.date)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.isHalfDay)
      ..writeByte(3)
      ..write(obj.isPredefined)
      ..writeByte(4)
      ..write(obj.isReligious);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HolidayAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class DayAssignmentAdapter extends TypeAdapter<DayAssignment> {
  @override
  final typeId = 3;

  @override
  DayAssignment read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DayAssignment(
      day: (fields[0] as num).toInt(),
      nurseIds: fields[1] == null
          ? const []
          : (fields[1] as List).cast<String>(),
      techId: fields[2] as String?,
      tech16bId: fields[3] as String?,
      shift16aIds: fields[4] == null
          ? const []
          : (fields[4] as List).cast<String>(),
      customShifts: fields[5] == null
          ? const {}
          : (fields[5] as Map).cast<String, String>(),
      extraShifts: fields[6] == null
          ? const {}
          : (fields[6] as Map).cast<String, String>(),
      extraTechIds: fields[7] == null
          ? const []
          : (fields[7] as List).cast<String>(),
    );
  }

  @override
  void write(BinaryWriter writer, DayAssignment obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.day)
      ..writeByte(1)
      ..write(obj.nurseIds)
      ..writeByte(2)
      ..write(obj.techId)
      ..writeByte(3)
      ..write(obj.tech16bId)
      ..writeByte(4)
      ..write(obj.shift16aIds)
      ..writeByte(5)
      ..write(obj.customShifts)
      ..writeByte(6)
      ..write(obj.extraShifts)
      ..writeByte(7)
      ..write(obj.extraTechIds);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DayAssignmentAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class MonthPlanAdapter extends TypeAdapter<MonthPlan> {
  @override
  final typeId = 4;

  @override
  MonthPlan read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return MonthPlan(
      year: (fields[0] as num).toInt(),
      month: (fields[1] as num).toInt(),
      unavailableDays: fields[2] == null
          ? const {}
          : (fields[2] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      assignments: fields[3] == null
          ? const {}
          : (fields[3] as Map).cast<int, DayAssignment>(),
      generatedAt: fields[4] as DateTime?,
      isLocked: fields[5] == null ? false : fields[5] as bool,
      seed: (fields[6] as num?)?.toInt(),
      nurseOnly: fields[7] == null ? false : fields[7] as bool,
      overtimeRequests: fields[8] == null
          ? const {}
          : (fields[8] as Set).cast<String>(),
      annualLeave: fields[9] == null
          ? const {}
          : (fields[9] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      radiationLeave: fields[10] == null
          ? const {}
          : (fields[10] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      sickLeave: fields[12] == null
          ? const {}
          : (fields[12] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      requestedShifts: fields[11] == null
          ? const {}
          : (fields[11] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      dayShiftOverrides: fields[13] == null
          ? const {}
          : (fields[13] as Map).cast<int, String>(),
      handovers: fields[14] == null
          ? const {}
          : (fields[14] as Map).cast<String, String>(),
      techDayShifts: fields[15] == null
          ? const {}
          : (fields[15] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
      preferredDays: fields[16] == null
          ? const {}
          : (fields[16] as Map).map(
              (dynamic k, dynamic v) =>
                  MapEntry(k as String, (v as List).cast<int>()),
            ),
    );
  }

  @override
  void write(BinaryWriter writer, MonthPlan obj) {
    writer
      ..writeByte(17)
      ..writeByte(0)
      ..write(obj.year)
      ..writeByte(1)
      ..write(obj.month)
      ..writeByte(2)
      ..write(obj.unavailableDays)
      ..writeByte(3)
      ..write(obj.assignments)
      ..writeByte(4)
      ..write(obj.generatedAt)
      ..writeByte(5)
      ..write(obj.isLocked)
      ..writeByte(6)
      ..write(obj.seed)
      ..writeByte(7)
      ..write(obj.nurseOnly)
      ..writeByte(8)
      ..write(obj.overtimeRequests)
      ..writeByte(9)
      ..write(obj.annualLeave)
      ..writeByte(10)
      ..write(obj.radiationLeave)
      ..writeByte(11)
      ..write(obj.requestedShifts)
      ..writeByte(12)
      ..write(obj.sickLeave)
      ..writeByte(13)
      ..write(obj.dayShiftOverrides)
      ..writeByte(14)
      ..write(obj.handovers)
      ..writeByte(15)
      ..write(obj.techDayShifts)
      ..writeByte(16)
      ..write(obj.preferredDays);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthPlanAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class RosterSettingsAdapter extends TypeAdapter<RosterSettings> {
  @override
  final typeId = 5;

  @override
  RosterSettings read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RosterSettings(
      nursesPerDay: fields[0] == null ? 2 : (fields[0] as num).toInt(),
      techsPerDay: fields[1] == null ? 1 : (fields[1] as num).toInt(),
      shiftHours: fields[2] == null ? 24 : (fields[2] as num).toInt(),
      secondaryTechShiftHours: fields[10] == null
          ? 16
          : (fields[10] as num).toInt(),
      dailyRequiredHours: fields[3] == null ? 7 : (fields[3] as num).toDouble(),
      maxEveryOtherDayChain: fields[4] == null ? 2 : (fields[4] as num).toInt(),
      maxExtraOverAverage: (fields[5] as num?)?.toInt(),
      forbidConsecutiveDays: fields[6] == null ? true : fields[6] as bool,
      holidayCountsAsWeekend: fields[7] == null ? true : fields[7] as bool,
      halfDayHolidayIsHalfWorkday: fields[8] == null ? true : fields[8] as bool,
      halfDayRequiredHours: fields[9] == null
          ? 5
          : (fields[9] as num).toDouble(),
      customShifts: fields[11] == null
          ? const []
          : (fields[11] as List).cast<CustomShift>(),
      shiftHourlyRate: fields[12] == null ? 0 : (fields[12] as num).toDouble(),
      riskyUnit: fields[13] == null ? false : fields[13] as bool,
      payHourCap: fields[14] == null ? 0 : (fields[14] as num).toInt(),
      pairRules: fields[15] == null
          ? const []
          : (fields[15] as List).cast<PairRule>(),
    );
  }

  @override
  void write(BinaryWriter writer, RosterSettings obj) {
    writer
      ..writeByte(16)
      ..writeByte(0)
      ..write(obj.nursesPerDay)
      ..writeByte(1)
      ..write(obj.techsPerDay)
      ..writeByte(2)
      ..write(obj.shiftHours)
      ..writeByte(3)
      ..write(obj.dailyRequiredHours)
      ..writeByte(4)
      ..write(obj.maxEveryOtherDayChain)
      ..writeByte(5)
      ..write(obj.maxExtraOverAverage)
      ..writeByte(6)
      ..write(obj.forbidConsecutiveDays)
      ..writeByte(7)
      ..write(obj.holidayCountsAsWeekend)
      ..writeByte(8)
      ..write(obj.halfDayHolidayIsHalfWorkday)
      ..writeByte(9)
      ..write(obj.halfDayRequiredHours)
      ..writeByte(10)
      ..write(obj.secondaryTechShiftHours)
      ..writeByte(11)
      ..write(obj.customShifts)
      ..writeByte(12)
      ..write(obj.shiftHourlyRate)
      ..writeByte(13)
      ..write(obj.riskyUnit)
      ..writeByte(14)
      ..write(obj.payHourCap)
      ..writeByte(15)
      ..write(obj.pairRules);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RosterSettingsAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class CustomShiftAdapter extends TypeAdapter<CustomShift> {
  @override
  final typeId = 6;

  @override
  CustomShift read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CustomShift(
      code: fields[0] as String,
      startMinute: fields[1] == null ? 8 * 60 : (fields[1] as num).toInt(),
      hours: (fields[2] as num).toDouble(),
      fillsSeat: fields[3] == null ? true : fields[3] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, CustomShift obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.code)
      ..writeByte(1)
      ..write(obj.startMinute)
      ..writeByte(2)
      ..write(obj.hours)
      ..writeByte(3)
      ..write(obj.fillsSeat);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomShiftAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class SeniorityAdapter extends TypeAdapter<Seniority> {
  @override
  final typeId = 7;

  @override
  Seniority read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return Seniority.normal;
      case 1:
        return Seniority.senior;
      case 2:
        return Seniority.novice;
      default:
        return Seniority.normal;
    }
  }

  @override
  void write(BinaryWriter writer, Seniority obj) {
    switch (obj) {
      case Seniority.normal:
        writer.writeByte(0);
      case Seniority.senior:
        writer.writeByte(1);
      case Seniority.novice:
        writer.writeByte(2);
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SeniorityAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class PairRuleAdapter extends TypeAdapter<PairRule> {
  @override
  final typeId = 8;

  @override
  PairRule read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PairRule(
      a: fields[0] as String,
      b: fields[1] as String,
      together: fields[2] == null ? false : fields[2] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, PairRule obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.a)
      ..writeByte(1)
      ..write(obj.b)
      ..writeByte(2)
      ..write(obj.together);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PairRuleAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
