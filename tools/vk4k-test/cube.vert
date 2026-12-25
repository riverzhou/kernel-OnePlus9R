#version 460

layout(push_constant) uniform Push {
	mat4 view_proj;
} pc;

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec3 in_normal;
layout(location = 2) in mat4 in_model;
layout(location = 6) in vec4 in_color;

layout(location = 0) out vec3 v_color;
layout(location = 1) out vec3 v_normal;

void main()
{
	vec4 world = in_model * vec4(in_pos, 1.0);
	gl_Position = pc.view_proj * world;
	v_normal = mat3(in_model) * in_normal;
	v_color = in_color.rgb;
}
