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
    float screenX, screenY;   // kích thước cửa sổ (pt)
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
};

vertex LGOut lg_vertex(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    LGOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

static float3 lg_bg(texture2d<float> bg, sampler s, constant LGUniforms &u, float2 local, float lvl) {
    float2 w = float2(u.originX, u.originY) + local * float2(u.scaleX, u.scaleY);
    float2 uv = w / float2(u.screenX, u.screenY);
    // Bốn mẫu lệch nhau để làm mờ đều, đỡ lộ ô vuông của mip.
    float2 px = 1.0 / float2(bg.get_width(), bg.get_height());
    float k = exp2(lvl) * 0.5;
    float3 c = bg.sample(s, uv + float2(-k,  k) * px, level(lvl)).rgb;
    c += bg.sample(s, uv + float2( k,  k) * px, level(lvl)).rgb;
    c += bg.sample(s, uv + float2(-k, -k) * px, level(lvl)).rgb;
    c += bg.sample(s, uv + float2( k, -k) * px, level(lvl)).rgb;
    return c * 0.25;
}

fragment float4 lg_fragment(LGOut in [[stage_in]],
                            constant LGUniforms &u [[buffer(0)]],
                            texture2d<float> bg [[texture(0)]],
                            sampler s [[sampler(0)]]) {
    float2 size = float2(u.sizeX, u.sizeY);
    float2 p = in.uv * size;
    float2 hs = size * 0.5;
    float2 q = p - hs;
    float r = min(u.radius, min(hs.x, hs.y));
    float2 d2 = abs(q) - (hs - r);
    float sd = length(max(d2, 0.0)) + min(max(d2.x, d2.y), 0.0) - r;   // < 0 bên trong

    float cover = 1.0 - smoothstep(-0.6, 0.6, sd);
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
    float disp = min(thickness * (tanT - tanR), bz * 1.5) * (t < 1.0 ? 1.0 : 0.0);

    float3 col;
    float dr = disp * (1.0 - u.dispersion);
    float dg = disp;
    float db = disp * (1.0 + u.dispersion);
    col.r = lg_bg(bg, s, u, p - n * dr, u.mip).r;
    col.g = lg_bg(bg, s, u, p - n * dg, u.mip).g;
    col.b = lg_bg(bg, s, u, p - n * db, u.mip).b;

    // Độ rực màu như kính của Apple + lớp phủ màu nhẹ.
    float lum = dot(col, float3(0.299, 0.587, 0.114));
    col = mix(float3(lum), col, u.saturation);
    float3 tint = float3(u.tintR, u.tintG, u.tintB);
    col = mix(col, tint, u.tintA);

    // Ánh sáng: nguồn ở góc trái trên; viền Fresnel mảnh + glare ở hai phía đối diện.
    float2 L = normalize(float2(-0.55, -0.83));
    float edgeLine = 1.0 - smoothstep(0.0, 1.3, depth);
    float vert = 0.35 + 0.65 * abs(n.y);                       // mép trên/dưới sáng hơn mép hai bên
    float fres = edgeLine * vert * mix(0.32, 0.9, 1.0 - u.dark);
    float wide = exp(-depth / max(bz * 0.45, 1.0));
    float g1 = pow(saturate(dot(n, L)), 2.2);
    float g2 = pow(saturate(dot(n, -L)), 2.8) * 0.65;
    float glare = (g1 + g2) * wide * u.specular * (1.0 + 0.8 * u.press);
    col += float3(fres + glare);

    // Sợi viền tối rất nhẹ ở giao diện sáng để kính còn rõ trên nền trắng.
    float outline = (1.0 - smoothstep(0.0, 0.8, abs(sd + 0.45))) * 0.10 * (1.0 - u.dark);
    col *= (1.0 - outline);

    col = clamp(col + 0.04 * u.press, 0.0, 1.0);
    return float4(col * cover, cover);
}
