import 'dart:convert';
import 'dart:typed_data';

/// Minimal protobuf wire-format reader.
///
/// Implements just enough of the protobuf encoding to decode Mihon's
/// `index.pb` extension store index (see `index.proto` in
/// keiyoushi/extensions-source / tachiyomix): varint, fixed32, fixed64 and
/// length-delimited fields, with nested messages decoded lazily.
class ProtoMessage {
  ProtoMessage._(this._fields);

  /// field number -> list of decoded values. Length-delimited payloads are
  /// kept as raw [Uint8List] unless [parseNested] requests decoding.
  final Map<int, List<Object>> _fields;

  static ProtoMessage parse(Uint8List bytes) {
    final fields = <int, List<Object>>{};
    var offset = 0;
    while (offset < bytes.length) {
      final tag = _readVarint(bytes, offset);
      offset = tag.next;
      final fieldNumber = tag.value >> 3;
      final wireType = tag.value & 0x7;
      if (fieldNumber == 0) break;
      switch (wireType) {
        case 0: // varint
          final v = _readVarint(bytes, offset);
          offset = v.next;
          fields.putIfAbsent(fieldNumber, () => []).add(v.value);
        case 1: // fixed64
          if (offset + 8 > bytes.length) return ProtoMessage._(fields);
          final dv = ByteData.sublistView(bytes, offset, offset + 8);
          fields
              .putIfAbsent(fieldNumber, () => [])
              .add(dv.getUint64(0, Endian.little));
          offset += 8;
        case 2: // length-delimited
          final len = _readVarint(bytes, offset);
          offset = len.next;
          if (offset + len.value > bytes.length) return ProtoMessage._(fields);
          fields
              .putIfAbsent(fieldNumber, () => [])
              .add(Uint8List.sublistView(bytes, offset, offset + len.value));
          offset += len.value;
        case 5: // fixed32
          if (offset + 4 > bytes.length) return ProtoMessage._(fields);
          final dv = ByteData.sublistView(bytes, offset, offset + 4);
          fields
              .putIfAbsent(fieldNumber, () => [])
              .add(dv.getUint32(0, Endian.little));
          offset += 4;
        default:
          // Groups (3/4) and unknown wire types: stop parsing this message.
          return ProtoMessage._(fields);
      }
    }
    return ProtoMessage._(fields);
  }

  List<Object>? _values(int field) => _fields[field];

  /// Varint value for [field], or null.
  int? getInt(int field) {
    final values = _values(field);
    if (values == null || values.isEmpty) return null;
    final v = values.last;
    return v is int ? v : null;
  }

  /// String value for [field], or null. Length-delimited UTF-8 payloads only.
  String? getString(int field) {
    final values = _values(field);
    if (values == null || values.isEmpty) return null;
    final v = values.last;
    if (v is int) return v.toString();
    if (v is Uint8List) {
      try {
        return utf8.decode(v, allowMalformed: true);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// All length-delimited values of [field] decoded as UTF-8 strings.
  List<String> getStringList(int field) {
    final values = _values(field);
    if (values == null) return const [];
    final out = <String>[];
    for (final v in values) {
      if (v is Uint8List) {
        out.add(utf8.decode(v, allowMalformed: true));
      } else if (v is int) {
        out.add(v.toString());
      }
    }
    return out;
  }

  /// Nested message for [field], or null.
  ProtoMessage? getMessage(int field) {
    final values = _values(field);
    if (values == null || values.isEmpty) return null;
    final v = values.last;
    return v is Uint8List ? ProtoMessage.parse(v) : null;
  }

  /// All nested messages stored under repeated field [field].
  List<ProtoMessage> getMessageList(int field) {
    final values = _values(field);
    if (values == null) return const [];
    return [
      for (final v in values)
        if (v is Uint8List) ProtoMessage.parse(v),
    ];
  }
}

class _VarintResult {
  const _VarintResult(this.value, this.next);
  final int value;
  final int next;
}

_VarintResult _readVarint(Uint8List bytes, int offset) {
  var result = 0;
  var shift = 0;
  var i = offset;
  while (i < bytes.length) {
    final b = bytes[i++];
    result |= (b & 0x7F) << shift;
    if (b & 0x80 == 0) break;
    shift += 7;
    if (shift > 63) break;
  }
  return _VarintResult(result, i);
}
