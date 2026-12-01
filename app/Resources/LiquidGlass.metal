// Liquid Glass cho iOS 12: kính lồi có độ dày thật. Viết riêng cho Mochy (không dùng mã của bên khác).
//  - Hình dạng: khoảng cách có dấu (SDF) tới hình chữ nhật bo góc; hướng pháp tuyến lấy từ SDF.
//  - Khúc xạ: mép kính là mặt lồi hình cung tròn; tia nhìn thẳng góc bị bẻ theo định luật Snell, độ lệch
//    đáy kính = độ dày * (tan(góc tới) - tan(góc khúc xạ)), lấy mẫu nền lệch vào trong.
//  - Tán sắc: ba kênh R/G/B dùng độ lệch hơi khác nhau.
//  - Highlight: viền Fresnel mảnh + vệt sáng glare theo hướng ánh sáng ở hai phía đối diện.
#include <metal_stdlib>
using namespace metal;

struct LGOut { float4 position [[position]]; float2 uv; };

// Toàn bộ là float (không có float2/float4) để bố cục bộ nhớ khớp tuyệt đối với struct Swift.
struct LGUniforms {
    float sizeX, sizeY;       // kích thước kính (pt)
    float originX, originY;   // góc trái trên của kính trong cửa sổ (pt)
    float scaleX, scaleY;     // tỉ lệ hiển thị / kích thước gốc (nút đang phồng)
    float regionX, regionY;   // vùng nền được chụp: góc trái trên trong cửa sổ (pt)
    float atlasX, atlasY;     // vị trí vùng đó trong ảnh chụp (px)
    float ppp;                // số px chụp trên mỗi pt
    float radius;             // bo góc (pt)
    float dark;               // 1 = giao diện tối
    float tintR, tintG, tintB, tintA;
    float ior;                // chiết suất
    float bezel;              // bề rộng mép lồi (pt)
    float dispersion;         // độ tán sắc
    float specular;           // độ sáng highlight
    float mip;                // mức mip để làm mờ nền
    float press;              // 0..1 độ nhấn
    float saturation;
    float refraction;         // hệ số độ dày (0 = không khúc xạ)
    float lens;               // 1 = thấu kính nhấc lên: khúc xạ cả icon của thanh tab
    float mag;                // độ phóng đại bên trong thấu kính
    float barX, barY, barW, barH;  // khung thanh tab trong cửa sổ (pt) để ánh xạ ảnh icon
};

vertex LGOut lg_vertex(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    LGOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// Màu "cảnh" tại một điểm trong cửa sổ: nền đã mờ; với thấu kính thì cộng thêm thân thanh tab + icon của nó.
static float3 lg_scene(texture2d<float> bg, texture2d<float> content, sampler s, constant LGUniforms &u, float2 w, float lvl) {
    float2 atlas = (w - float2(u.regionX, u.regionY)) * u.ppp + float2(u.atlasX, u.atlasY);
    float2 size = float2(bg.get_width(), bg.get_height());
    float2 uv = atlas / size;
    float2 px = 1.0 / size;
    float3 c;
    if (lvl < 0.01) {
        c = bg.sample(s, uv, level(0.0)).rgb;      // một lần lấy mẫu song tuyến (thấu kính: giữ nét)
    } else {
        // Blur nhẹ: 4 mẫu song tuyến lệch ±lvl điểm ảnh (nền được chụp ở mức 0, không cần mipmap).
        float k = lvl;
        c = bg.sample(s, uv + float2(-k,  k) * px, level(0.0)).rgb;
        c += bg.sample(s, uv + float2( k,  k) * px, level(0.0)).rgb;
        c += bg.sample(s, uv + float2(-k, -k) * px, level(0.0)).rgb;
        c += bg.sample(s, uv + float2( k, -k) * px, level(0.0)).rgb;
        c *= 0.25;
    }
    if (u.lens > 0.5) {
        // Thanh tab nhìn xuyên qua thấu kính: CHỈ trong hình thanh (viên thuốc) mới có "thân kính" (nền mờ + phủ màu + biểu tượng/chữ);
        // ngoài thanh là nền thật, nên thấy rõ mép thanh bị khúc xạ như ảnh iOS.
        float2 half2 = float2(u.barW, u.barH) * 0.5;
        float2 pc = w - (float2(u.barX, u.barY) + half2);
        float2 qb = abs(pc) - half2 + float2(half2.y);
        float sdBar = length(max(qb, float2(0.0))) + min(max(qb.x, qb.y), 0.0) - half2.y;
        float inside = 1.0 - smoothstep(-0.6, 0.6, sdBar);
        float kb = 3.0;   // nền thân thanh mờ hơn nền ngoài (kính thanh tab có blur)
        float3 blurred = bg.sample(s, uv + float2(-kb,  kb) * px, level(0.0)).rgb;
        blurred += bg.sample(s, uv + float2( kb,  kb) * px, level(0.0)).rgb;
        blurred += bg.sample(s, uv + float2(-kb, -kb) * px, level(0.0)).rgb;
        blurred += bg.sample(s, uv + float2( kb, -kb) * px, level(0.0)).rgb;
        blurred *= 0.25;
        float3 body = mix(blurred, u.dark > 0.5 ? float3(0.04, 0.04, 0.06) : float3(1.0), 0.26);
        float2 cuv = (w - float2(u.barX, u.barY)) / float2(u.barW, u.barH);
        constexpr sampler cs(coord::normalized, address::clamp_to_zero, filter::linear);
        float4 ic = content.sample(cs, cuv);
        float3 barCol = ic.rgb + body * (1.0 - ic.a);
        // Mép thanh: một nét sáng mảnh để thấy hình thanh bên trong thấu kính.
        float edgeLine = exp(-(sdBar * sdBar) / 0.5);
        barCol = 1.0 - (1.0 - barCol) * (1.0 - edgeLine * (u.dark > 0.5 ? 0.30 : 0.16));
        c = mix(c, barCol, inside);
        c = mix(c, 1.0 - (1.0 - c) * (1.0 - edgeLine * (u.dark > 0.5 ? 0.30 : 0.16)), (1.0 - inside) * step(0.001, edgeLine));
    }
    return c;
}

fragment float4 lg_fragment(LGOut in [[stage_in]],
                            constant LGUniforms &u [[buffer(0)]],
                            texture2d<float> bg [[texture(0)]],
                            texture2d<float> content [[texture(1)]],
                            sampler s [[sampler(0)]]) {
    float2 size = float2(u.sizeX, u.sizeY);
    float2 p = in.uv * size;
    float2 hs = size * 0.5;
    float2 q = p - hs;
    float r = min(u.radius, min(hs.x, hs.y));
    float2 d2 = abs(q) - (hs - r);
    float sd = length(max(d2, 0.0)) + min(max(d2.x, d2.y), 0.0) - r;   // < 0 bên trong

    // Khử răng cưa theo đúng cỡ điểm ảnh (fwidth) thay vì dải cố định: mép sắc trên máy 3x, vẫn mịn trên máy 2x.
    float aa = clamp(fwidth(sd) * 0.8, 0.05, 0.6);
    float cover = 1.0 - smoothstep(-aa, aa, sd);
    if (cover <= 0.0) return float4(0.0);

    // Pháp tuyến hướng ra ngoài.
    float2 sg = float2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0);
    float2 n;
    if (d2.x > 0.0 || d2.y > 0.0) n = normalize(max(d2, 0.0)) * sg;
    else n = (d2.x > d2.y) ? float2(sg.x, 0.0) : float2(0.0, sg.y);

    float depth = max(-sd, 0.0);
    float bz = max(u.bezel, 1.0);
    float t = clamp(depth / bz, 0.0, 1.0);

    // Mặt lồi hình cung tròn: độ dốc dh/dt = (1-t)/sqrt(1-(1-t)^2).
    float om = 1.0 - t;
    float slope = om / sqrt(max(1.0 - om * om, 0.0025));
    float sinT = slope * rsqrt(1.0 + slope * slope);
    float sinR = sinT / u.ior;
    float tanT = sinT * rsqrt(max(1.0 - sinT * sinT, 0.0004));
    float tanR = sinR * rsqrt(max(1.0 - sinR * sinR, 0.0004));
    float thickness = bz * u.refraction;
    // Giới hạn độ lệch để mép không lấy mẫu từ xa (nguyên nhân vòng cầu vồng quanh kính); lệch tối đa ~ 1 bề rộng bezel.
    float disp = min(thickness * (tanT - tanR), bz * (u.lens > 0.5 ? 0.9 : 1.8)) * (t < 1.0 ? 1.0 : 0.0)
               * smoothstep(0.0, 0.14, t);   // mép ngoài cùng lấy mẫu gần như không lệch: không tạo vệt dày/sáng thứ hai sát viền trên nền nhiều chi tiết

    float2 c0 = hs;
    float mg = max(u.mag, 1.0);
    float2 base = c0 + (p - c0) / mg;                       // phóng đại bên trong thấu kính
    float2 org = float2(u.originX, u.originY);
    float2 sc = float2(u.scaleX, u.scaleY);
    float dr = disp * (1.0 - u.dispersion);
    float dg = disp;
    float db = disp * (1.0 + u.dispersion);
    float3 col;
    if (disp < 0.001) {
        // Phần giữa kính không khúc xạ: ba kênh màu cùng một điểm lấy mẫu → lấy một lần (kết quả y hệt, ít hơn 2/3 lượt đọc texture).
        col = lg_scene(bg, content, s, u, org + base * sc, u.mip);
    } else {
        col.r = lg_scene(bg, content, s, u, org + (base - n * dr) * sc, u.mip).r;
        col.g = lg_scene(bg, content, s, u, org + (base - n * dg) * sc, u.mip).g;
        col.b = lg_scene(bg, content, s, u, org + (base - n * db) * sc, u.mip).b;
    }

    // Độ rực màu như kính của Apple + lớp phủ màu nhẹ.
    float lum = dot(col, float3(0.299, 0.587, 0.114));
    col = mix(float3(lum), col, u.saturation);
    float3 tint = float3(u.tintR, u.tintG, u.tintB);
    col = mix(col, tint, u.tintA);

    // Hình thanh tab nhìn xuyên thấu kính: vẽ lại mép + thân thanh ở đúng vị trí thật (không khúc xạ), để luôn thấy thanh dù nội dung bị bẻ cong.
    if (u.lens > 0.5) {
        float2 w0 = org + p * sc;
        float2 halfB = float2(u.barW, u.barH) * 0.5;
        float2 pcB = w0 - (float2(u.barX, u.barY) + halfB);
        float2 qB = abs(pcB) - halfB + float2(halfB.y);
        float sdB = length(max(qB, float2(0.0))) + min(max(qB.x, qB.y), 0.0) - halfB.y;
        float inB = 1.0 - smoothstep(-0.8, 0.8, sdB);
        float eB = exp(-(sdB * sdB) / 0.9);
        col = mix(col, col * (u.dark > 0.5 ? 0.80 : 0.93), inB);
        col = 1.0 - (1.0 - col) * (1.0 - eB * (u.dark > 0.5 ? 0.42 : 0.22));
    }

    // Viền chỉ ở mép TRÊN và DƯỚI (mờ dần về hai bên, không có cung chéo).
    float vtb = smoothstep(0.35, 0.95, abs(n.y));
    // Viền kính kiểu iOS: MỘT nét sáng mảnh, mềm, chỉ ở mép trên/dưới (dày dần về giữa mỗi cạnh nhờ vtb). Không còn nét đen nào chồng lên.
    // Nền tối: hoà "screen" để nét sáng hiện rõ mà không cháy. Nền sáng: cùng một nét đó chuyển thành nét xám rất nhẹ, vẫn chỉ là một đường.
    float d = depth - 0.55;
    float line = exp(-(d * d) / 0.32) * vtb;
    float rimLum = dot(col, float3(0.299, 0.587, 0.114));
    float bright = smoothstep(0.55, 0.92, rimLum);
    float hl = min(line * mix(0.30, 0.50, 1.0 - u.dark) * (1.0 - bright), 0.6);
    col = 1.0 - (1.0 - col) * (1.0 - hl);
    col *= 1.0 - line * 0.10 * bright;

    col = clamp(col, 0.0, 1.0);
    return float4(col * cover, cover);
}
