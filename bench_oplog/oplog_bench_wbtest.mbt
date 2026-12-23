///|
/// Deterministic PRNG (splitmix64) mirroring the seeded-rng data generation
/// of desert-rust's desert_benchmarks (distribution parity; exact bytes
/// differ, which does not affect throughput).
struct SplitMix64 {
  mut state : UInt64
}

///|
fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed, }
}

///|
fn SplitMix64::next(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E3779B97F4A7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Random u64 in [0, bound).
fn SplitMix64::below(self : SplitMix64, bound : UInt64) -> UInt64 {
  self.next() % bound
}

///|
const ALPHANUMERIC : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"

///|
fn SplitMix64::alphanumeric(self : SplitMix64, len : Int32) -> String {
  let sb = StringBuilder()
  for _i in 0..<len {
    let idx = self.below(62UL).to_int()
    match ALPHANUMERIC.get_char(idx) {
      Some(c) => sb.write_char(c)
      None => ()
    }
  }
  sb.to_string()
}

///|
fn SplitMix64::uuid(self : SplitMix64) -> Uuid {
  { msb: self.next(), lsb: self.next(), }
}

///|
fn bench_bytes(size : Int32, seed : Int32) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(size, b'\x00')
  let mut k = seed
  for i in 0..<size {
    arr[i] = (k % 251).to_byte()
    k = k + 1
  }
  Bytes::from_array(arr)
}

///|
fn SplitMix64::random_value(
  self : SplitMix64,
  depth : Int32,
  payload_size : Int32,
) -> Value {
  // Restrict to the cases the Rust data generator actually produces:
  // U8 lists, plus a spread of scalar/transparent cases for variety.
  if depth <= 0 {
    let case = self.below(6UL).to_int()
    match case {
      0 => U8(self.below(256UL).to_byte())
      1 => Bool(self.below(2UL) == 1UL)
      2 => U32(self.next().to_int().reinterpret_as_uint())
      3 => U64(self.next())
      4 => String(self.alphanumeric(8))
      _ => F64(self.next().reinterpret_as_double())
    }
  } else {
    // U8 list of payload_size — the payload carrier in the Rust generator.
    let items : Array[Value] = []
    for _i in 0..<payload_size {
      items.push(U8(self.below(256UL).to_byte()))
    }
    List(items)
  }
}

///|
fn SplitMix64::cmp_random_entry(
  self : SplitMix64,
  payload_size : Int32,
) -> OplogEntry {
  let ts = Timestamp::{
    millis: 1700000000L + self.below(3000000000UL).reinterpret_as_int64(),
  }
  match self.below(7UL).to_int() {
    0 =>
      // ImportedFunctionInvoked: response + side_effect payloads.
      CompletePromise(
        ts,
        self.promise_id(payload_size),
        bench_bytes(payload_size, 0),
      )
    1 => {
      let items : Array[Value] = []
      let inner : Array[Value] = []
      for _i in 0..<payload_size {
        inner.push(U8(self.below(256UL).to_byte()))
      }
      items.push(List(inner))
      let invoke : OplogEntry = ExportedFunctionInvoked(
        ts,
        self.alphanumeric(16),
        items,
        self.invocation_key(),
        self.calling_convention(),
      )
      invoke
    }
    2 => {
      let items : Array[Value] = []
      let inner : Array[Value] = []
      for _i in 0..<payload_size {
        inner.push(U8(self.below(256UL).to_byte()))
      }
      items.push(List(inner))
      ExportedFunctionCompleted(
        ts,
        items,
        self.below(0xFFFFFFFFUL).to_int().to_int64(),
      )
    }
    3 => CreatePromise(ts, self.promise_id(payload_size))
    4 =>
      CompletePromise(
        ts,
        self.promise_id(payload_size),
        bench_bytes(payload_size, 1),
      )
    5 => Suspend(ts)
    _ => Error(ts)
  }
}

///|
fn SplitMix64::promise_id(
  self : SplitMix64,
  _payload_size : Int32,
) -> PromiseId {
  {
    worker_id: {
      template_id: { uuid: self.uuid(), },
      worker_name: self.alphanumeric(8),
    },
    oplog_idx: self.next().to_int(),
  }
}

///|
fn SplitMix64::invocation_key(self : SplitMix64) -> InvocationKey? {
  if self.below(2UL) == 1UL {
    Some({ value: self.alphanumeric(16), })
  } else {
    None
  }
}

///|
fn SplitMix64::calling_convention(self : SplitMix64) -> CallingConvention? {
  match self.below(4UL).to_int() {
    0 => None
    1 => Some(Component)
    2 => Some(Stdio)
    _ => Some(StdioEventloop)
  }
}

///|
/// Replicates desert-rust's benchmark(): 10000 entries per payload size,
/// serialize each entry (with the 1-byte version prefix), 10 rounds,
/// report total size + average round duration. Same for deserialization.
test "oplog macro comparison vs desert-rust" {
  let payload_sizes = [16, 256, 1024, 16384]
  for payload_size in payload_sizes {
    let rng = SplitMix64::new(0x5DEECE66DUL + payload_size.to_uint64())
    let entries : Array[OplogEntry] = []
    for _i in 0..<10000 {
      entries.push(rng.cmp_random_entry(payload_size))
    }
    let sb = StringBuilder()
    sb.write_string("payload=")
    sb.write_string(payload_size.to_string())
    // Serialize: 10 rounds, average.
    let mut total_size : Int64 = 0L
    let ser_start = @bench.monotonic_clock_start()
    for _round in 0..<10 {
      for entry in entries {
        let bytes = @desert.serialize_to_bytes(entry)
        total_size = total_size + bytes.length().to_int64()
      }
    }
    let ser_us = @bench.monotonic_clock_end(ser_start) / 10.0
    sb.write_string(" ser_us=")
    sb.write_string(ser_us.to_string())
    // Snapshot serialized bytes for the deserialization rounds.
    let serialized : Array[Bytes] = []
    for entry in entries {
      serialized.push(@desert.serialize_to_bytes(entry))
    }
    let deser_start = @bench.monotonic_clock_start()
    for _round in 0..<10 {
      let mut checksum : Int64 = 0L
      for bytes in serialized {
        let back : OplogEntry = @desert.deserialize_exhaustive(bytes)
        let entry_size : Int64 = match back {
          CompletePromise(_, _, data) => data.length().to_int64()
          Suspend(_) => 1L
          _ => 0L
        }
        checksum = checksum + entry_size
      }
      let _ = it_keep_us(checksum)
    }
    let deser_us = @bench.monotonic_clock_end(deser_start) / 10.0
    sb.write_string(" deser_us=")
    sb.write_string(deser_us.to_string())
    sb.write_string(" total_size_all_rounds=")
    sb.write_string(total_size.to_string())
    println(sb.to_string())
  }
}

///|
fn it_keep_us(value : Int64) -> Int64 {
  value
}
