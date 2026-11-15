// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'learned_format_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class LearnedFormatModelAdapter extends TypeAdapter<LearnedFormatModel> {
  @override
  final int typeId = 36;

  @override
  LearnedFormatModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LearnedFormatModel(
      bankKey: fields[0] == null ? '' : fields[0] as String,
      totalAnchor: fields[1] as String?,
      minAnchor: fields[2] as String?,
      dateAnchor: fields[3] as String?,
      cardAnchor: fields[4] as String?,
      learnedAt: fields[5] as DateTime?,
      hitCount: fields[6] == null ? 0 : fields[6] as int,
    );
  }

  @override
  void write(BinaryWriter writer, LearnedFormatModel obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.bankKey)
      ..writeByte(1)
      ..write(obj.totalAnchor)
      ..writeByte(2)
      ..write(obj.minAnchor)
      ..writeByte(3)
      ..write(obj.dateAnchor)
      ..writeByte(4)
      ..write(obj.cardAnchor)
      ..writeByte(5)
      ..write(obj.learnedAt)
      ..writeByte(6)
      ..write(obj.hitCount);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LearnedFormatModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
