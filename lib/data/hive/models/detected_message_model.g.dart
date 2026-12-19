// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'detected_message_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class DetectedMessageModelAdapter extends TypeAdapter<DetectedMessageModel> {
  @override
  final int typeId = 35;

  @override
  DetectedMessageModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DetectedMessageModel(
      id: fields[0] == null ? '' : fields[0] as String,
      packageName: fields[1] == null ? '' : fields[1] as String,
      sender: fields[2] == null ? '' : fields[2] as String,
      body: fields[3] == null ? '' : fields[3] as String,
      receivedAt: fields[4] as DateTime,
      intent: fields[5] == null ? 'statement' : fields[5] as String,
      status: fields[6] == null ? 'review' : fields[6] as String,
      bankKey: fields[7] as String?,
      cardId: fields[8] as String?,
      totalAmount: fields[9] as double?,
      totalStart: fields[10] as int?,
      totalEnd: fields[11] as int?,
      minAmount: fields[12] as double?,
      minStart: fields[13] as int?,
      minEnd: fields[14] as int?,
      dueDate: fields[15] as DateTime?,
      dateStart: fields[16] as int?,
      dateEnd: fields[17] as int?,
      cardLast4: fields[18] as String?,
      cardStart: fields[19] as int?,
      cardEnd: fields[20] as int?,
      note: fields[21] == null ? '' : fields[21] as String,
      paymentId: fields[22] as String?,
      undoPaidAmount: fields[24] as double?,
      undoDueAmount: fields[25] as double?,
      undoIsPaid: fields[26] as bool?,
      undoPaymentDate: fields[27] as DateTime?,
      undoCardBillingDate: fields[28] as DateTime?,
      undoCardDueDate: fields[29] as DateTime?,
      notDuplicate: fields[30] == null ? false : fields[30] as bool,
      unsure: fields[31] == null ? '' : fields[31] as String,
    );
  }

  @override
  void write(BinaryWriter writer, DetectedMessageModel obj) {
    writer
      ..writeByte(31)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.packageName)
      ..writeByte(2)
      ..write(obj.sender)
      ..writeByte(3)
      ..write(obj.body)
      ..writeByte(4)
      ..write(obj.receivedAt)
      ..writeByte(5)
      ..write(obj.intent)
      ..writeByte(6)
      ..write(obj.status)
      ..writeByte(7)
      ..write(obj.bankKey)
      ..writeByte(8)
      ..write(obj.cardId)
      ..writeByte(9)
      ..write(obj.totalAmount)
      ..writeByte(10)
      ..write(obj.totalStart)
      ..writeByte(11)
      ..write(obj.totalEnd)
      ..writeByte(12)
      ..write(obj.minAmount)
      ..writeByte(13)
      ..write(obj.minStart)
      ..writeByte(14)
      ..write(obj.minEnd)
      ..writeByte(15)
      ..write(obj.dueDate)
      ..writeByte(16)
      ..write(obj.dateStart)
      ..writeByte(17)
      ..write(obj.dateEnd)
      ..writeByte(18)
      ..write(obj.cardLast4)
      ..writeByte(19)
      ..write(obj.cardStart)
      ..writeByte(20)
      ..write(obj.cardEnd)
      ..writeByte(21)
      ..write(obj.note)
      ..writeByte(22)
      ..write(obj.paymentId)
      ..writeByte(24)
      ..write(obj.undoPaidAmount)
      ..writeByte(25)
      ..write(obj.undoDueAmount)
      ..writeByte(26)
      ..write(obj.undoIsPaid)
      ..writeByte(27)
      ..write(obj.undoPaymentDate)
      ..writeByte(28)
      ..write(obj.undoCardBillingDate)
      ..writeByte(29)
      ..write(obj.undoCardDueDate)
      ..writeByte(30)
      ..write(obj.notDuplicate)
      ..writeByte(31)
      ..write(obj.unsure);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DetectedMessageModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
