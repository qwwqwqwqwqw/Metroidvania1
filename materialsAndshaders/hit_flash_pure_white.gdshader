shader_type canvas_item;

// 加强版受击纯白 shader（作用于 slime）。
//
// 相比 white_flash.gdshader 的改进：
// 1. 峰值真正纯白。原 shader 末尾 `* COLOR` 会在 mix 之后再乘一次顶点色
//    （含 modulate），导致 amount=1.0 时白色被压回原色——实测永远到不了纯白。
//    本 shader 改为直接写出结果，只保留 alpha，峰值可彻底变白。
// 2. 中间调亮度补偿。sRGB 空间直接 mix 会让中间值偏暗
//    （实测 amount=0.5 时亮度 0.569，线性空间为 0.744，差 0.175），
//    这就是「白闪后原本色调变深」的根因；这里按抛物线抬升中间调。
// 3. flash_color 可配置，便于调出带色温的白闪。
//
// 注意：不要手动做 sRGB<->线性 转换。实测 Forward+ 下 2D 画布本身就在
// sRGB 空间工作，手动转换反而会把颜色压暗。

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
// 白闪目标色，默认纯白
uniform vec3 flash_color = vec3(1.0, 1.0, 1.0);
// 中间调亮度补偿强度，0 = 关闭
uniform float brightness_boost : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	vec4 base_color = texture(TEXTURE, UV);
	vec3 mixed = mix(base_color.rgb, flash_color, flash_amount);
	// 补偿 sRGB 空间混合造成的中间调偏暗：
	// 抛物线在 amount=0 与 1 时为 0，仅中间值抬升，不影响两端
	float mid = 4.0 * flash_amount * (1.0 - flash_amount);
	mixed = clamp(mixed + vec3(mid * brightness_boost * 0.18), 0.0, 1.0);
	// 不乘 COLOR：fragment() 里 COLOR 已是贴图色，相乘会把白色压回原色
	COLOR = vec4(mixed, base_color.a);
}
