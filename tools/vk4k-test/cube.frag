#version 460

layout(location = 0) in vec3 v_color;
layout(location = 1) in vec3 v_normal;
layout(location = 0) out vec4 out_color;

void main()
{
	vec3 n = normalize(v_normal);
	vec3 light = normalize(vec3(0.45, 0.8, 0.55));
	vec3 view_dir = normalize(vec3(-0.25, 0.35, -1.0));
	float diffuse = max(dot(n, light), 0.0);
	float rim = pow(1.0 - max(dot(n, view_dir), 0.0), 2.5);
	float spec = pow(max(dot(reflect(-light, n), view_dir), 0.0), 32.0);
	vec3 col = v_color * (0.24 + 0.76 * diffuse);
	col += vec3(0.09, 0.12, 0.18) * rim;
	col += vec3(1.0, 0.95, 0.85) * spec * 0.30;
	out_color = vec4(col, 1.0);
}
