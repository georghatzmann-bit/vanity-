// Mischt die Lichtbilder einer Szene live: Licht an und aus, ein Lichtstreif ueber den Chrom, etwas Tiefe bei Bewegung, Rauch.
// Uebersetzen: kunst/shader.sh (ps_2_0, damit es auch ohne Grafikkarte und in den Pruefbildern laeuft) -> assets/buehne.ps
sampler2D Bilder : register(s1);   // 2 x 2: grund, streif / strich, lampe
sampler2D Tiefe : register(s2);
sampler2D Korn : register(s3);
float4 Licht : register(c0);       // Staerke von grund, streif, strich, lampe
float4 Ausschnitt : register(c1);  // Massstab xy, Verschiebung zw, schon auf ein Viertel der Bilder gerechnet
float4 Fahrt : register(c2);       // Verschiebung nach Tiefe xy, Rauch, Helligkeit
float4 Streif : register(c3);      // Ort, Schaerfe, Staerke, Schraege
float4 Rauch : register(c4);       // Ort xy, Zeit zw
float4 main(float2 uv : TEXCOORD) : COLOR
{
    float2 p = uv * Ausschnitt.xy + Ausschnitt.zw;
    p += tex2D(Tiefe, p * 2).r * Fahrt.xy;
    float3 a = tex2D(Bilder, p).rgb, b = tex2D(Bilder, p + float2(.5, 0)).rgb, c = tex2D(Bilder, p + float2(0, .5)).rgb, d = tex2D(Bilder, p + .5).rgb;
    float s = saturate(1 - abs(dot(uv, float2(1, Streif.w)) - Streif.x) * Streif.y);
    float3 l = a * a * Licht.x + b * b * (s * s * Streif.z + Licht.y) + c * c * Licht.z + d * d * Licht.w;
    float2 k = uv - Rauch.xy; float4 t = k.xyxy * float4(1.1, .9, 1.9, 1.5) + Rauch.zwzw * float4(1, 1, -1, 1.6); t = abs(frac(t) * 2 - 1);
    float n = tex2D(Korn, t.xy).r * tex2D(Korn, t.zw).r * saturate(1 - dot(k, k) * 5);
    l += float3(1, .84, .6) * (n * Fahrt.z);
    l *= Fahrt.w; l /= l * .186 + .847;
    return float4(sqrt(l), 1);
}
