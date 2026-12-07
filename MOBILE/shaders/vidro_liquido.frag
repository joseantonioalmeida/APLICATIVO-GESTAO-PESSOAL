#version 460 core
// Vidro líquido. Como uma gota: o miolo é calmo (para o texto ser lido) e a
// borda é uma lente que puxa para dentro o que está em volta, separa as cores,
// reflete a luz em arcos e mostra a espessura num contorno duplo.
// O desfoque já veio de um filtro anterior.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 u_tamanho;    // preenchido pelo motor
uniform vec4 u_area;       // x, y, largura, altura da peça (pixels da tela)
uniform float u_raio;
uniform float u_faixa;     // largura da borda que refrata
uniform float u_forca;     // deslocamento máximo
uniform vec4 u_tinta;      // cor e quanto dela
uniform vec2 u_ajuste;     // luminosidade do miolo: multiplica e soma
uniform float u_brilho;    // força dos reflexos
uniform float u_px;        // pixels por ponto
uniform float u_presenca;  // 0 a 1: o vidro surge ganhando refração

uniform sampler2D u_fundo;

out vec4 cor;

float caixa(vec2 p, vec2 meio, float r) {
  vec2 q = abs(p) - meio + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 ler(vec2 ponto) {
  vec2 uv = clamp(ponto / u_tamanho, 0.0, 1.0);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_fundo, uv).rgb;
}

// Média de quatro pontos vizinhos: texto nítido espremido pela lente viraria
// um chuvisco colorido.
vec3 macio(vec2 ponto, float raio) {
  vec2 a = vec2(raio, raio * 0.4);
  vec2 b = vec2(-raio * 0.4, raio);
  return 0.25 * (ler(ponto + a) + ler(ponto - a) + ler(ponto + b) + ler(ponto - b));
}

vec3 viva(vec3 c, float quanto) {
  float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
  return clamp(mix(vec3(l), c, quanto), 0.0, 1.0);
}

// Traço fino e macio a [onde] da borda, para dentro.
float fio(float dentro, float onde, float largura) {
  float x = (dentro - onde) / largura;
  return exp(-x * x);
}

void main() {
  vec2 ponto = FlutterFragCoord().xy;
  vec2 meio = u_area.zw * 0.5;
  vec2 p = ponto - (u_area.xy + meio);
  float d = caixa(p, meio, u_raio);
  float dentro = max(-d, 0.0);

  // Direção para fora da borda mais próxima.
  vec2 n = vec2(
    caixa(p + vec2(1.0, 0.0), meio, u_raio) - caixa(p - vec2(1.0, 0.0), meio, u_raio),
    caixa(p + vec2(0.0, 1.0), meio, u_raio) - caixa(p - vec2(0.0, 1.0), meio, u_raio)
  );
  n = n / max(length(n), 0.0001);

  // 0 na borda, 1 onde o miolo começa.
  float x = clamp(dentro / u_faixa, 0.0, 1.0);
  float curva = pow(1.0 - x, 2.4);
  vec2 desvio = n * u_forca * curva * u_presenca;

  float espalha = 2.2 * u_px * curva * u_presenca;
  vec3 fundo = vec3(
    macio(ponto + desvio * 1.08, espalha).r,
    macio(ponto + desvio, espalha).g,
    macio(ponto + desvio * 0.92, espalha).b
  );

  // Miolo: ajustado e tingido, para a leitura.
  vec3 miolo = viva(fundo, 1.5) * u_ajuste.x + u_ajuste.y;
  miolo = mix(miolo, u_tinta.rgb, u_tinta.a);
  // Borda: limpa, viva e um pouco mais luminosa (a lente concentra a luz).
  vec3 borda = viva(fundo, 1.7) * 1.12 + 0.035;
  // Tinta forte (o botão principal) segue colorida até a beirada.
  borda = mix(borda, u_tinta.rgb, u_tinta.a * u_tinta.a * 0.75);
  float limpa = 1.0 - smoothstep(0.0, 0.7, x);
  vec3 c = mix(miolo, borda, limpa * 0.9);
  c = mix(fundo, c, u_presenca);

  vec2 luz = normalize(vec2(-0.62, -0.78));
  float frente = dot(n, luz);
  float forte = u_brilho * u_presenca;

  // Franjas: quente de um lado, fria do outro.
  float lado = dot(n, normalize(vec2(-1.0, 0.35)));
  vec3 franja = lado > 0.0
      ? vec3(1.0, 0.62, 0.28) * lado
      : vec3(0.30, 0.82, 1.0) * -lado;
  c += franja * curva * 0.16 * forte;

  // Contorno duplo: linha de fora, sombra e linha de dentro.
  c *= 1.0 - 0.20 * fio(dentro, 2.6 * u_px, 1.2 * u_px) * u_presenca;
  c += fio(dentro, 6.0 * u_px, 1.4 * u_px) * (0.04 + 0.10 * frente * frente) * forte;
  float aro = 1.0 - smoothstep(0.0, 1.3 * u_px, dentro);
  c += aro * (0.22 + 0.78 * pow(abs(frente), 3.0)) * forte;

  // Reflexos em arco: no alto à esquerda e, mais fraco, embaixo à direita.
  float arco = pow(max(frente, 0.0), 18.0) + 0.7 * pow(max(-frente, 0.0), 18.0);
  c += arco * fio(dentro, 4.2 * u_px, 2.0 * u_px) * 1.15 * forte;
  // Clarão largo e suave junto à luz.
  c += pow(max(frente, 0.0), 4.0) * curva * 0.12 * forte;

  cor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
