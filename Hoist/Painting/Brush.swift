/// The brush, in Metal. Compiled when the app starts, so building needs no extra Xcode component.
///
/// A flag here is a sheet of cloth in (u, v): u runs from the hoist to past the fly, v from top to
/// bottom. Up to `FRAY` it is the flag; just beyond that the paint runs out, and strokes and wash
/// widen, soften and break up into the page. Nothing narrows to a point.
/// Long strokes carry the drawing, and a wash pools under them where the folds face the viewer.
enum Brush {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;

        constant float FRAY = 0.92;
        constant float REACH = 0.36;
        constant int COLS = 56, ROWS = 24;
        constant int STEPS = 110;
        constant float TAU = 6.2831853;

        struct Frame {
            float2 view, origin, size;
            float time;   // seconds, drives the wind
            float head;   // how far the brush has got, in u
            float tail;   // how far the flag has blown away, in u
            float gust;   // 1 is a steady breeze
            float dark;   // 1 on a dark page
            float pixel;  // points per pixel
            float margin; // points over which paint fades out at the edge of its view
            float seed;   // the flag's own fly edge
            float dry;    // 0 is wet paint in the wind, and 1 the flag as it really is, flat and still
        };
        struct Stroke { float4 a; float4 b; };  // v, start, end, half width; seed, darken, hem, delay
        struct Drop { float4 a; float4 b; };    // v, along, dx, dy; radius, phase, speed

        static float hash(int x, int y, int s) {
            uint n = uint(x) * 374761393u + uint(y) * 668265263u + uint(s) * 982451653u;
            n = (n ^ (n >> 13)) * 1274126177u;
            return float((n ^ (n >> 16)) & 0xFFFFu) / 65535.0;
        }
        static float noise(float x, float y, int s) {
            float2 f = floor(float2(x, y)), t = float2(x, y) - f;
            t = t * t * (3 - 2 * t);
            int i = int(f.x), j = int(f.y);
            return mix(mix(hash(i, j, s), hash(i + 1, j, s), t.x), mix(hash(i, j + 1, s), hash(i + 1, j + 1, s), t.x), t.y);
        }
        static float cloud(float x, float y, int s) {
            return noise(x, y, s) * 0.55 + noise(x * 2.1, y * 2.1, s + 1) * 0.3 + noise(x * 4.3, y * 4.3, s + 2) * 0.15;
        }

        static float phase(float u, float v, constant Frame &f) { return TAU * (1.15 * u + 0.2 * v - 0.42 * f.time) - 3.715; }
        static float fold(float u, float v, constant Frame &f) { return 0.5 + 0.5 * sin(phase(u, v, f) + 0.9); }

        /// How far it has dried here. It comes to rest from the hoist out, so the last of the wind leaves by the fly.
        static float calm(float u, constant Frame &f) { return smoothstep(0.0, 1.0, f.dry * 1.5 - 0.5 * min(u, 1.0)); }

        static float2 cloth(float u, float v, constant Frame &f) {
            float e = max(0.0, u - FRAY), H = f.size.y, sway = 1 - calm(u, f);
            float w = phase(u, v, f), lift = 0.11 * f.gust * sway * H * pow(min(u, 1.3), 0.7);
            // Folds draw the cloth in, but not the loose paint past the fly, or it would bunch into a hard edge.
            float draw = cos(phase(min(u, FRAY - 0.06), v, f));
            float2 p = float2(u * f.size.x + 0.055 * f.size.x * sway * draw * min(u, 1.0),
                              v * H * (1 - 0.08 * sway * min(u, 1.0)) + lift * sin(w) + lift * 0.25 * sin(2.1 * w + 1));
            // Past the fly the paint is loose, and spreads a little on the wind.
            p.y += H * e * ((v - 0.5) * 0.3 + 0.5 * f.gust * (noise(v * 5 + f.seed, f.time * 0.7, 31) - 0.5));
            return f.origin + p;
        }

        /// 1 where there is paint: behind the brush, and not yet carried off by the wind.
        static float wet(float u, float delay, constant Frame &f) {
            return smoothstep(0.0, 0.2, f.head - delay - u) * smoothstep(0.0, 0.28, u - f.tail + delay * 0.8);
        }

        /// How far the paint has run out, from 0 on the flag to 1 where the page is bare.
        /// The edge is an uneven one, further out in some places than others.
        static float spent(float u, float v, constant Frame &f) {
            float reach = 0.07 + 0.24 * smoothstep(0.15, 0.85, noise(v * 3.6 + f.seed, 0.5, 21)) + 0.06 * noise(v * 12 + f.seed, 0.5, 22);
            return saturate((u - (FRAY - 0.11)) / (reach + 0.11));
        }

        static float4 place(float2 p, constant Frame &f) {
            return float4(p.x / f.view.x * 2 - 1, 1 - p.y / f.view.y * 2, 0, 1);
        }

        /// The flag's own colour. Pure white would vanish into a white page, and pure black into a dark one.
        static float4 pigment(texture2d<float> art, float u, float v, float blur, constant Frame &f) {
            constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
            float4 c = art.sample(s, float2(clamp(u / FRAY, 0.004, 0.996), clamp(v, 0.004, 0.996)), level(blur));
            c.rgb /= max(c.a, 0.001);
            float light = dot(c.rgb, float3(0.3, 0.59, 0.11)), high = max3(c.r, c.g, c.b), low = min3(c.r, c.g, c.b);
            float white = smoothstep(0.80, 0.90, light) * (1 - smoothstep(0.08, 0.16, high - low));
            c.rgb = mix(c.rgb, mix(float3(0.796, 0.843, 0.886), float3(0.91, 0.94, 0.965), f.dark), white);
            c.rgb = mix(c.rgb, float3(0.27, 0.33, 0.40), (1 - smoothstep(0.05, 0.2, high)) * f.dark);
            return c;
        }
        static float4 deepen(float4 c, float by, float d, constant Frame &f) {
            float light = dot(c.rgb, float3(0.3, 0.59, 0.11)), pale = smoothstep(0.7, 0.8, light) * (1 - smoothstep(0.08, 0.14, abs(c.r - c.b)));
            float3 ink = mix(c.rgb, float3(0.047, 0.106, 0.227), (by + 0.16 * d) * mix(1.0, 0.55, pale));
            return float4(mix(ink, mix(c.rgb, float3(1), 0.16 * d), f.dark), c.a);
        }

        /// Loose paint can drift past the edge of a page header. It thins out there and is not cut off.
        static float inside(float4 at, constant Frame &f) {
            if (f.margin <= 0) return 1;
            float2 p = at.xy * f.pixel;
            return smoothstep(0.0, f.margin, min(min(p.y, f.view.y - p.y), f.view.x - p.x));
        }

        // Strokes

        struct StrokeOut { float4 at [[position]]; float u, v, d, darken, cover, side, soft; };

        vertex StrokeOut strokeVertex(uint i [[vertex_id]], uint n [[instance_id]], constant Frame &f [[buffer(0)]],
                                      constant Stroke *strokes [[buffer(1)]]) {
            Stroke s = strokes[n];
            bool hem = s.b.z > 0.5;
            float t = float(i / 2) / STEPS, side = i % 2 == 0 ? -1 : 1, u = mix(s.a.y, s.a.z, t);
            float v = clamp(s.a.x + (hem ? 0.0 : (noise(u * 2.4, s.b.x, 0) - 0.5) * 0.035), 0.0, 0.9999);
            float2 p = cloth(u, v, f), q = cloth(u + 0.004, v, f), dir = normalize(q - p + float2(1e-5, 0));
            float d = fold(u, v, f);
            float dry = hem ? 1.0 : mix(0.35, 1.0, smoothstep(0.24, 0.5, noise(u * 13, s.b.x * 0.7, 5) * 0.62 + d * 0.42));
            // As it runs out a stroke gets wider, fainter and softer at its sides, and skips over the paper.
            float gone = spent(u, v, f), here = wet(u, s.b.w, f), soft = max(gone, 1 - here);
            float skip = noise(u * 16, s.b.x * 1.3, 8) * 0.65 + noise(s.b.x * 2.1, 0.5, 9) * 0.35;
            float faint = pow(gone, mix(1.0, 0.7, f.dark)); // pale paint on a dark page holds its edge for longer
            float left = (1 - smoothstep(skip - 0.05, skip + 0.45, faint)) * (1 - smoothstep(0.5, 1.0, faint)) * here;
            float w = s.a.w * f.size.y * (0.36 + 0.95 * pow(d, 1.7)) * dry * (0.5 + noise(u * 4.2, s.b.x * 0.23, 6))
                * smoothstep(0.0, 0.03, t) * (1 + 1.6 * soft);
            float least = f.pixel * 0.45, half_ = max(w, least);
            StrokeOut o;
            o.at = place(p + float2(-dir.y, dir.x) * side * half_, f);
            o.u = u; o.v = v + side * half_ / f.size.y * 0.6; o.d = d; o.darken = s.b.y * (1 - gone);
            o.cover = saturate(w / least) * left * (1 - calm(u, f));
            o.side = side; o.soft = soft;
            return o;
        }
        fragment float4 strokeFragment(StrokeOut in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
            float4 c = deepen(pigment(art, in.u, in.v, 0, f), in.darken, in.d, f);
            float feather = mix(1.0, 1 - smoothstep(0.0, 1.0, abs(in.side)), saturate(in.soft * 1.6));
            float a = 0.95 * in.cover * feather * c.a * inside(in.at, f);
            return float4(c.rgb * a, a);
        }

        // Wash

        struct WashOut { float4 at [[position]]; float u, v; };

        vertex WashOut washVertex(uint i [[vertex_id]], constant Frame &f [[buffer(0)]]) {
            int cell = i / 6, k = i % 6, x = cell % COLS + (k == 1 || k == 2 || k == 4 ? 1 : 0), y = cell / COLS + (k == 2 || k == 4 || k == 5 ? 1 : 0);
            WashOut o;
            o.u = float(x) / COLS * (FRAY + REACH); o.v = clamp(float(y) / ROWS, 0.0005, 0.9995);
            o.at = place(cloth(o.u, o.v, f), f);
            return o;
        }
        fragment float4 washFragment(WashOut in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
            float d = fold(in.u, in.v, f), n = cloud(in.u * 5, in.v * 3.2, 3), rough = cloud(in.u * 26, in.v * 15, 11);
            float pool = n * 0.62 + d * 0.5 + (rough - 0.5) * 0.16;
            float g = 0.3 + 0.7 * smoothstep(0.34, 0.64, pool);
            // Wet colour gathers at its edge as it dries.
            float rim = smoothstep(0.36, 0.46, pool) * (1 - smoothstep(0.46, 0.60, pool));
            // Past the fly it blooms into the paper: cloudy, further out than the strokes, and with no edge of its own.
            float gone = spent(in.u, in.v, f), out = saturate((in.u - FRAY + 0.06) / (REACH + 0.06)), bloom = cloud(in.u * 8 + f.seed, in.v * 5, 41);
            g = mix(g, 0.8, smoothstep(0.0, 0.4, gone)) * (1 - mix(0.62, 0.4, f.dark) * smoothstep(0.1, 0.8, gone)) * (1 - smoothstep(bloom - 0.35, bloom + 0.4, out)) * (1 - smoothstep(0.45, 1.0, out));
            float hem = mix(0.05, 0.24, gone);
            float edge = smoothstep(0.0, hem, in.v + (rough - 0.5) * 0.05) * smoothstep(0.0, hem, 1 - in.v + (rough - 0.5) * 0.05);
            float hoist = smoothstep(0.0, 0.07, in.u + (rough - 0.5) * 0.06);
            float4 c = pigment(art, in.u, in.v, 1.2 + 3 * gone, f);
            c.rgb = mix(c.rgb, c.rgb * 0.82, rim * 0.6 * (1 - f.dark) * (1 - gone));
            float light = dot(c.rgb, float3(0.3, 0.59, 0.11)), pale = smoothstep(0.72, 0.8, light) * (1 - smoothstep(0.08, 0.14, abs(c.r - c.b)));
            float a = g * edge * hoist * c.a * mix(0.88, 0.5, pale) * (0.86 + 0.28 * (rough - 0.5)) * wet(in.u, 0.1 + 0.16 * n, f) * inside(in.at, f);
            // Under the strokes the true colours come through as it dries, up to a clean edge.
            constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
            float px = 0.5 * f.pixel / f.size.x, within = 1 - smoothstep(FRAY - px, FRAY + px, in.u);
            return mix(float4(c.rgb * a, a), art.sample(s, float2(in.u / FRAY, in.v)) * within, calm(in.u, f));
        }

        // Spatter, carried down the wind

        struct DropOut { float4 at [[position]]; float2 q; float v, cover; };

        vertex DropOut dropVertex(uint i [[vertex_id]], uint n [[instance_id]], constant Frame &f [[buffer(0)]],
                                  constant Drop *drops [[buffer(1)]]) {
            Drop s = drops[n];
            float2 q = float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1);
            float u = FRAY + REACH * s.a.y;
            float life = fract(f.time * s.b.z + s.b.y), H = f.size.y;
            float2 p = cloth(u, s.a.x, f) + H * (s.a.zw + float2(0.2 * life, s.a.w * life));
            DropOut o;
            o.at = place(p + q * (s.b.x * H + f.pixel), f);
            o.q = q; o.v = s.a.x;
            o.cover = wet(u, 0.15, f) * smoothstep(0.0, 0.15, life) * (1 - smoothstep(0.6, 1.0, life)) * (1 - smoothstep(0.0, 0.6, f.dry));
            return o;
        }
        fragment float4 dropFragment(DropOut in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
            float4 c = deepen(pigment(art, FRAY, in.v, 0, f), 0.1, 0, f);
            float r = length(in.q), a = 0.5 * in.cover * c.a * inside(in.at, f) * (1 - smoothstep(0.1, 1.0, r));
            return float4(c.rgb * a, a);
        }
        """
}
