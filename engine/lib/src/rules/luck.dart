const luckMin = 0.8; // placeholders
const luckMax = 1.2;

/// The match's luck for [key] (what is being decided, e.g. a battle step and
/// a side): from [luckMin] to [luckMax], always the same for the same [seed]
/// and [key].
///
/// Hand-written, not dart:math's Random: Random's sequence may change between
/// Dart versions, and a replay or the server must give the same result
/// forever. 32-bit maths only, so it is the same on the web too.
double luck(int seed, String key) =>
    luckMin + (luckMax - luckMin) * roll(seed, key);

/// The match's dice for [key]: from 0 to 1, always the same for the same
/// [seed] and [key]. `roll(seed, key) < p` happens with chance p.
double roll(int seed, String key) {
  var h = 0x811c9dc5 ^ (seed & 0xffffffff); // FNV-1a hash of the key...
  for (final c in key.codeUnits) {
    h = _mul32(h ^ c, 0x01000193);
  }
  h ^= h >> 16; // ...then mixed, so close keys give unrelated numbers
  h = _mul32(h, 0x7feb352d);
  h ^= h >> 15;
  h = _mul32(h, 0x846ca68b);
  h ^= h >> 16;
  return h / 0xffffffff;
}

/// a × b kept to 32 bits, without products above 2^53 (exact on the web).
int _mul32(int a, int b) =>
    (a * (b & 0xffff) + (((a * (b >> 16)) & 0xffff) << 16)) & 0xffffffff;
