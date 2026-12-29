/// How the painted globe is drawn, in Metal. The web version has the same in `web/js/world.js`.
///
/// Three kinds of mark: `ground` is the world itself, paper with a wash of land and one loaded stroke round its edge.
/// `sheet` is anything already painted, on a sheet that always faces you: flags, figures, poles. `hair` is one hair of a
/// dry brush, and many of them make the strokes of a figure that is seen close.
enum WorldInk {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;
        constant float TAU = 6.2831853;

        struct Scene {
            float4x4 vp;
            float4 eye, right, over, ahead;
            float4 lens;  // how wide and how tall the view is at distance 1, how far it is shifted up, how small it is drawn
            float4 dock;  // where the middle of the view is drawn; the size of the picture in pixels
            float4 paper, ink, pale, deep, sea;
            float4 a;     // time, how loose the flags are, how strong the wash is, how much of the edge is drawn
            float4 b;     // how thick the edge is, in pixels; the size of a pixel at distance 1
        };

        static float hash(int x, int y) {
            uint n = uint(x) * 374761393u + uint(y) * 668265263u + 982451653u;
            n = (n ^ (n >> 13)) * 1274126177u;
            return float((n ^ (n >> 16)) & 0xFFFFu) / 65535.0;
        }
        static float noise(float2 p) {
            float2 i = floor(p), f = p - i; int2 k = int2(i);
            f = f * f * (3 - 2 * f);
            return mix(mix(hash(k.x, k.y), hash(k.x + 1, k.y), f.x), mix(hash(k.x, k.y + 1), hash(k.x + 1, k.y + 1), f.x), f.y);
        }
        static float cloud(float2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 7) * 0.3 + noise(p * 4.3 + 19) * 0.15; }

        // The world

        struct GroundOut { float4 at [[position]]; float2 q; };
        vertex GroundOut groundVertex(uint i [[vertex_id]]) {
            float2 q = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1);
            return { float4(q, 0, 1), q };
        }
        // The grain of the brush at a place, coarse to fine, and how much of a dry stroke of sea is there.
        static float4 brush(float lat, float lon, float edge) {
            float2 g = float2(lon * cos(lat * 0.6), lat);
            float c1 = cloud(g * 5 + 3), c2 = cloud(g * 17), c3 = cloud(g * 60 + 11);
            float hairs = smoothstep(0.30, 0.52, noise(float2(g.x * 9 + c1 * 3, g.y * 260 + c2 * 6))), wave = noise(float2(g.x * 2.6 + c1, g.y * 60 + c1 * 4));
            return float4(c1, c2, c3, smoothstep(edge - 0.05, edge + 0.05, wave) * mix(0.15, 1.0, hairs));
        }
        fragment float4 groundFragment(GroundOut in [[stage_in]], constant Scene &s [[buffer(0)]], texture2d<float> chart [[texture(0)]], texture2d<float> one [[texture(1)]], texture2d<float> two [[texture(2)]]) {
            constexpr sampler smp(filter::linear, s_address::repeat, t_address::clamp_to_edge);
            float2 q = (in.q - s.dock.xy) / s.lens.w;
            float3 eye = s.eye.xyz, w = normalize(s.ahead.xyz + s.right.xyz * (q.x * s.lens.x) + s.over.xyz * ((q.y - s.lens.z) * s.lens.y));
            float reach = -dot(eye, w);
            if (reach <= 0) return 0;
            float3 p = eye + w * reach;
            float off = length(p), out = (off - 1) / (reach * s.b.y);
            if (out > 1) return 0;
            float3 n = off < 1 ? p - w * sqrt(1 - off * off) : p / off;
            float px = length(eye - n) * s.b.y, across = in.q.x * 0.5 + 0.5;

            // Land is an even wash that pools along its coasts, with an inked shore. The sea is paper, with a few dry strokes on it.
            float lat = asin(clamp(n.y, -1.0, 1.0)), lon = atan2(n.x, n.z), high = length(eye) - 1;
            float side = smoothstep(-0.25, 0.95, dot(n, normalize(s.right.xyz * 0.62 - s.over.xyz * 0.72 + normalize(eye) * 0.12))), edge = 0.80 - 0.30 * side;
            float4 b = brush(lat, lon, edge);
            // Longitude jumps at the date line, so the strokes of either side run on a little way into the other.
            float fold = TAU * 0.5 - abs(lon);
            if (fold < 0.2) b = mix(b, brush(lat, lon - sign(lon) * TAU, edge), 0.5 - 0.5 * smoothstep(0.0, 0.2, fold));
            float c1 = b.x, c2 = b.y, c3 = b.z;
            // From far off the coast is as loose as the brush. Close to, it is where it should be.
            float loose = 0.030 * smoothstep(1.0, 8.0, high) + 0.0008;
            float3 m3 = normalize(n + (float3(c2, c3, c1) - 0.5) * loose);
            float2 at = float2(atan2(m3.x, m3.z) / TAU + 0.5, 0.5 - asin(clamp(m3.y, -1.0, 1.0)) / 3.14159265);
            float shore = (chart.sample(smp, at, level(0)).r * 255 - 128) / 127 * 0.020944, soft = px * (0.7 + 1.6 * c3);
            float m = smoothstep(-soft, soft, shore), fine_ = px * s.b.z;
            float pool = exp(-max(shore, 0.0) / (0.0035 + fine_ * 5)), wash = m * (0.27 + 0.10 * (c1 - 0.5) + 0.07 * (c3 - 0.5) + 0.05 * side + 0.13 * pool);
            float sea = (1 - m) * b.w * (0.06 + 0.22 * side) * smoothstep(0.0, 0.02, -shore);
            float3 c = mix(s.paper.rgb, mix(s.pale.rgb, s.deep.rgb, 0.35 + 0.4 * side), saturate(wash * s.a.z));
            c = mix(c, s.sea.rgb, sea * s.a.z);
            float line = 1 - smoothstep(0.35, 1.1, abs(shore) / fine_);
            c = mix(c, s.deep.rgb, line * s.a.z * (0.30 + 0.35 * c3) * smoothstep(9.0, 3.0, high));
            // Borders come up as you get close, in a line too faint to be taken for a coast.
            float2 sides = abs(float2(one.sample(smp, at, level(0)).r, two.sample(smp, at, level(0)).r) * 255 - 128) / 127 * 0.0061087;
            float brink = min(sides.x, sides.y), near = smoothstep(4.6, 2.0, high);
            c = mix(c, s.deep.rgb, (1 - smoothstep(0.30, 0.95, brink / fine_)) * m * near * s.a.z * (0.34 + 0.22 * c3));

            // The rule: one loaded stroke along the edge of the world. Its grain keeps its size on the page however far off you are.
            float along = atan2(dot(n, s.right.xyz), dot(n, s.over.xyz)), size = log2(max(px * 260, 1e-6)), s0 = exp2(floor(size)), k = size - floor(size);
            // The two ends of the stroke meet at the foot of the world, so one of them is drawn to match the other.
            float join = smoothstep(2.3, 3.0, -along);
            float slow = mix(mix(noise(float2(along / s0 + 40, 1)), noise(float2(-along / s0 + 40, 1)), join), mix(noise(float2(along / s0 / 2 + 40, 1)), noise(float2(-along / s0 / 2 + 40, 1)), join), k);
            float in_ = max(1 - off, 0.0) / px / (s.b.x * (0.55 + 0.9 * slow));
            float fine = mix(mix(noise(float2(along / s0 * 2.2, in_ * 9)), noise(float2(-along / s0 * 2.2, in_ * 9)), join), mix(noise(float2(along / s0 * 1.1, in_ * 9)), noise(float2(-along / s0 * 1.1, in_ * 9)), join), k);
            float ink = (1 - smoothstep(0.86, 1.0, in_)) * mix(1.0, smoothstep(0.22, 0.44, fine + 0.30 * (1 - in_)), 0.35 + 0.65 * smoothstep(0.35, 0.8, slow));
            ink *= smoothstep(0.0, 0.07, s.a.w * 1.25 - across - 0.10 * fine);
            return float4(mix(c, s.ink.rgb, ink), 1) * saturate(0.5 - out);
        }

        // Whatever is painted already

        struct Sheet {
            float4 o;     // its top corner, and what it is: 0 a flag, 1 the flag being painted now, 2 a figure, 3 a pole, 4 a rope
            float4 x, y;  // its two edges; how it flutters, and how much
            float4 cell;  // which part of the picture is on it
            float4 k;     // how much is painted, how strong it is, whose inks
        };
        struct SheetOut { float4 at [[position]]; float2 q, t; float4 k [[flat]]; float kind [[flat]], beat [[flat]]; };

        vertex SheetOut sheetVertex(uint i [[vertex_id]], uint n [[instance_id]], constant Scene &s [[buffer(0)]], constant Sheet *sheets [[buffer(1)]]) {
            constexpr int COLS = 18;
            int cell = i / 6, k = i % 6;
            Sheet a = sheets[n];
            float2 q = float2(float(cell % COLS + (k == 1 || k == 2 || k == 4 ? 1 : 0)) / COLS, float(cell / COLS + (k == 2 || k == 4 || k == 5 ? 1 : 0)) / 3);
            // The wind stirs the loose end: the fly of a flag, and whatever trails behind a figure.
            bool flag = a.o.w < 1.5;
            float loose = flag ? pow(q.x, 1.2) : pow(1 - q.x, 1.6), w = TAU * (q.x * 0.9 + q.y * 0.15) * (flag ? -1 : 1) + s.a.x * 4.2 + a.x.w;
            float3 p = a.o.xyz + a.x.xyz * q.x + a.y.xyz * (q.y + a.y.w * loose * (sin(w) + 0.35 * sin(w * 1.9 + 1)));
            return { s.vp * float4(p, 1), q, a.cell.xy + q * a.cell.zw, a.k, a.o.w, a.x.w };
        }

        static float3 inked(constant float4 *inks, float at) {
            float x = saturate(at) * 3; int i = min(int(x), 2);
            return mix(inks[i].rgb, inks[i + 1].rgb, x - i);
        }
        /// The long tail of a figure is mostly its first ink, and its hands are its last.
        static float spread(float x) { return x < 0.55 ? x * 0.6 : x < 0.8 ? 0.33 + (x - 0.55) * 1.32 : 0.66 + (x - 0.8) * 1.7; }

        fragment float4 sheetFragment(SheetOut in [[stage_in]], constant Scene &s [[buffer(0)]], constant float4 *inks [[buffer(1)]],
                                      texture2d<float> flags [[texture(0)]], texture2d<float> now [[texture(1)]], texture2d<float> figures [[texture(2)]], texture2d<float> pole [[texture(3)]]) {
            constexpr sampler smp(filter::linear, mip_filter::linear, max_anisotropy(4), address::clamp_to_edge);
            float2 q = in.q; float loose = s.a.y, n = noise(float2(q.y * 11 + in.beat * 7, q.x * 2.5)), hair = noise(float2(q.y * 60 + in.beat * 3, q.x * 3));
            float4 f = flags.sample(smp, in.t), l = now.sample(smp, q);
            float drawn = figures.sample(smp, in.t).r, wood = pole.sample(smp, q).r;
            if (in.kind < 1.5) {
                // Seen from far off a flag is a few loose marks, with the paper showing between them.
                float marks = noise(float2(q.y * 9 + in.beat * 5, q.x * 1.5 + in.beat)) * 0.8 + noise(float2(q.y * 26 + in.beat * 9, q.x * 2.5)) * 0.2;
                float open = mix(1.0, smoothstep(0.27, 0.40, marks + 0.16 * (0.55 - q.x)), loose * 0.92);
                return (in.kind < 0.5 ? f * open : l) * smoothstep(0.0, 0.16, in.k.x * 1.45 - q.x - 0.16 * n - 0.10 * hair) * in.k.y;
            }
            constant float4 *own = inks + int(in.k.z) * 4;
            float a = in.k.x; float3 c;
            if (in.kind < 2.5) { // and of a figure, only the gesture
                c = inked(own, spread(q.x));
                a = drawn * smoothstep(0.0, 0.2, in.k.x * 1.4 - length((q - float2(0.8, 0.35)) * float2(1.0, 0.8)) - 0.15 * n) * smoothstep(loose * 0.46 - 0.12, loose * 0.46 + 0.10, q.x + 0.12 * (n - 0.5));
            } else if (in.kind < 3.5) {
                c = own[3].rgb;
                a = wood * smoothstep(0.0, 0.1, in.k.x * 1.12 - (1 - q.y)) * (1 - 0.55 * loose);
            } else c = mix(own[3].rgb, s.ink.rgb, 0.6);
            a *= in.k.y;
            return float4(c * a, a);
        }

        // A dry brush

        struct Brush {
            float4x4 vp;
            float4 o, x, y;     // where the drawing's 0, 0 is, and its two directions
            float4 inks[4];
            float4 a;           // how strong, where the inks begin, over what width, and 1 for the first ink only
        };
        struct Stroke {
            float4 p[4];        // up to eight points
            float4 a;           // how many, how wide, how dry, how much is drawn
            float4 b;           // its own luck, half the width of a hair, 1 for square ends, how much has gone
        };
        struct HairOut { float4 at [[position]]; float x; };

        static float grain(float x, float s) { return noise(float2(x, s * 57.3 + 0.5)); }
        static float2 through(constant Stroke &s, float t) {
            int n = int(s.a.x), k = min(int(t * (n - 1)), n - 2); float f = t * (n - 1) - k;
            float2 q[4];
            for (int i = 0; i < 4; i++) { int j = clamp(k - 1 + i, 0, n - 1); float4 v = s.p[j / 2]; q[i] = j % 2 ? v.zw : v.xy; }
            return 0.5 * (2 * q[1] + (q[2] - q[0]) * f + (2 * q[0] - 5 * q[1] + 4 * q[2] - q[3]) * f * f + (3 * q[1] - q[0] - 3 * q[2] + q[3]) * f * f * f);
        }
        /// Each hair lifts off the paper where it runs out of paint.
        vertex HairOut hairVertex(uint i [[vertex_id]], uint n [[instance_id]], constant Brush &b [[buffer(0)]], constant Stroke *strokes [[buffer(1)]], constant float2 *hairs [[buffer(2)]]) {
            constexpr int STEPS = 56;
            float2 h = hairs[n];
            constant Stroke &s = strokes[int(h.x)];
            float t = float(i / 2) / STEPS, side = i % 2 == 0 ? -1 : 1, j = h.y, luck = s.b.x, id = (j + 1) * 23;
            float2 p = through(s, t), d = through(s, min(t + 0.01, 1.0)) - through(s, max(t - 0.01, 0.0)), across = normalize(float2(-d.y, d.x) + float2(1e-7, 0));
            float wide = s.a.y / 2 * (s.b.z > 0.5 ? 1.0 : pow(sin(M_PI_F * saturate(t * 0.93 + 0.05)), 0.75)) * (0.82 + 0.36 * grain(t * 5, luck));
            float lift = grain(t * 7 + id * 0.37, luck + 9) * 0.62 + grain(id * 0.61, luck + 3) * 0.38;
            float need = s.a.z * (0.12 + 0.75 * t * t + 0.18 * abs(j)) + s.b.w * 1.1, stop = s.a.w * (1 - 0.10 * grain(id * 3.7, luck + 5));
            float on = smoothstep(need - 0.02, need + 0.05, lift) * smoothstep(0.0, 0.02, stop - t + 0.002) * step(0.001, s.a.w);
            p += across * (j * wide + side * s.b.y * on);
            return { b.vp * (b.o + b.x * p.x + b.y * p.y), p.x };
        }
        fragment float4 hairFragment(HairOut in [[stage_in]], constant Brush &b [[buffer(0)]]) {
            float3 c = b.a.w > 0.5 ? b.inks[0].rgb : inked(b.inks, spread(saturate((in.x - b.a.y) / b.a.z)));
            return float4(c * b.a.x, b.a.x);
        }
        """
}
