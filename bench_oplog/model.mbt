///|
/// Port of desert-rust's `desert_benchmarks/src/model.rs` oplog benchmark
/// model (the workload behind the published BENCHMARKS.md numbers): an
/// 8-case `OplogEntry` enum with `sorted_constructors` and a recursive
/// 22-case `Value` tree, version-0 wire format on both sides.

///|
/// 128-bit identifier, wire-encoded as 16 raw bytes (msb ++ lsb, BE).
#derive(Eq)
struct Uuid {
  msb : UInt64
  lsb : UInt64
}

///|
fn Uuid::from_parts(hi_seed : Int64, lo_seed : Int64) -> Uuid {
  {
    msb: hi_seed.reinterpret_as_uint64(),
    lsb: lo_seed.reinterpret_as_uint64(),
  }
}

///|
impl @desert.BinarySerializer for Uuid with fn serialize(self, ctx) {
  ctx.write_u64(self.msb)
  ctx.write_u64(self.lsb)
}

///|
impl @desert.BinaryDeserializer for Uuid with fn deserialize(ctx) {
  let msb = ctx.read_u64()
  let lsb = ctx.read_u64()
  { msb, lsb, }
}

///|
/// Milliseconds since the Unix epoch, wire-encoded as 8-byte BE u64
/// (matches desert-rust's hand-written Timestamp codec).
#derive(Eq)
struct Timestamp {
  millis : Int64
}

///|
impl @desert.BinarySerializer for Timestamp with fn serialize(self, ctx) {
  ctx.write_u64(self.millis.reinterpret_as_uint64())
}

///|
impl @desert.BinaryDeserializer for Timestamp with fn deserialize(ctx) {
  { millis: ctx.read_u64().reinterpret_as_int64(), }
}

///|
#desert(binary_codec)
#derive(Eq)
struct TemplateId {
  uuid : Uuid
}

///|
#desert(binary_codec)
#derive(Eq)
struct WorkerId {
  template_id : TemplateId
  worker_name : String
}

///|
#desert(binary_codec)
#derive(Eq)
struct PromiseId {
  worker_id : WorkerId
  oplog_idx : Int32
}

///|
#derive(Eq)
#desert(binary_codec, sorted_constructors)
enum WrappedFunctionType {
  ReadLocal
  ReadRemote
  WriteLocal
  WriteRemote
}

///|
#derive(Eq)
#desert(binary_codec, sorted_constructors)
enum CallingConvention {
  Component
  Stdio
  StdioEventloop
}

///|
#desert(binary_codec)
#derive(Eq)
struct InvocationKey {
  value : String
}

///|
/// The recursive dynamic-value tree from the Rust model. 22 cases in
/// declaration order; single-field cases are transparent on the wire.
#derive(Eq)
#desert(binary_codec)
enum Value {
  Bool(Bool)
  U8(Byte)
  U16(UInt16)
  U32(UInt32)
  U64(UInt64)
  S8(Byte)
  S16(Int16)
  S32(Int32)
  S64(Int64)
  F32(Float)
  F64(Double)
  Char(Char)
  String(String)
  List(Array[Value])
  Tuple(Array[Value])
  Record(Array[Value])
  Variant(UInt32, Value?)
  Enum(UInt32)
  Flags(Array[Bool])
  Option(Value?)
  Result(Result[Value?, Value?])
  Handle(String, UInt64)
}

///|
/// The 8-case oplog entry enum (sorted_constructors, like desert-scala
/// compat mode in the Rust model).
#derive(Eq)
#desert(binary_codec, sorted_constructors)
enum OplogEntry {
  CompletePromise(Timestamp, PromiseId, Bytes)
  CreatePromise(Timestamp, PromiseId)
  Debug(Timestamp, String)
  Error(Timestamp)
  ExportedFunctionCompleted(Timestamp, Array[Value], Int64)
  ExportedFunctionInvoked(
    Timestamp,
    String,
    Array[Value],
    InvocationKey?,
    CallingConvention?
  )
  ImportedFunctionInvoked(Timestamp, String, Bytes, Bytes, WrappedFunctionType)
  Suspend(Timestamp)
}

///|
pub extend Uuid with Eq::{not_equal, equal}

///|
pub extend Timestamp with Eq::{not_equal, equal}

///|
pub extend TemplateId with Eq::{not_equal, equal}

///|
pub extend WorkerId with Eq::{not_equal, equal}

///|
pub extend PromiseId with Eq::{not_equal, equal}

///|
pub extend WrappedFunctionType with Eq::{not_equal, equal}

///|
pub extend CallingConvention with Eq::{not_equal, equal}

///|
pub extend InvocationKey with Eq::{not_equal, equal}

///|
pub extend Value with Eq::{not_equal, equal}

///|
pub extend OplogEntry with Eq::{not_equal, equal}
