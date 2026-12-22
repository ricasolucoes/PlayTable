extends RefCounted

## O torno e o formão das peças: junta anéis, contornos e esferas numa malha
## só, com normal suave dentro de cada trecho e aresta viva entre trechos. O
## `MeshBuilder3D.revolve()` faceia o perfil inteiro, e madeira polida sem
## curva contínua não pega reflexo.
##
## A cor do vértice escurece os vãos: o renderizador móvel não tem oclusão de
## ambiente, e sem ela colar e pescoço viram a mesma mancha clara.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


func malha() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Gira um trecho do perfil em torno de Y. Cada ponto é (raio, altura, luz).
## Com três pontos ou mais o trecho vira curva; com dois, uma reta.
func tornear(pontos: Array, lados: int, passos := 4) -> void:
	var perfil := _curva(pontos, passos) if pontos.size() > 2 else pontos
	var base := _v.size()
	var total := perfil.size()
	for k in total:
		var antes: Vector3 = perfil[maxi(k - 1, 0)]
		var depois: Vector3 = perfil[mini(k + 1, total - 1)]
		var normal := Vector2(depois.y - antes.y, antes.x - depois.x).normalized()
		var p: Vector3 = perfil[k]
		for s in lados + 1:
			var a := TAU * s / lados
			_v.append(Vector3(cos(a) * p.x, p.y, sin(a) * p.x))
			_n.append(Vector3(cos(a) * normal.x, normal.y, sin(a) * normal.x))
			_c.append(Color(p.z, p.z, p.z))
	var linha := lados + 1
	for k in total - 1:
		for s in lados:
			var a := base + k * linha + s
			var b := a + linha
			_i.append_array([a, b + 1, b, a, a + 1, b + 1])


## Calota de esfera, do ângulo `de` (graus) até o topo.
func esfera(raio: float, altura: float, lados: int, de := -90.0, luz := 1.0) -> void:
	var pontos := []
	for k in 9:
		var a := deg_to_rad(lerpf(de, 90.0, k / 8.0))
		# O começo da calota encosta no colar: é o vão mais escuro da peça.
		pontos.append(Vector3(maxf(cos(a) * raio, 0.0), altura + sin(a) * raio, luz * lerpf(0.62, 1.0, minf(k / 2.0, 1.0))))
	tornear(pontos, lados, 1)


## Elipsoide solto: bolas da coroa, bochecha e olho do cavalo.
func bola(centro: Vector3, raios: Vector3, lados := 10, luz := 1.0, giro := Basis.IDENTITY) -> void:
	var base := _v.size()
	var aneis := maxi(6, lados / 2)
	for k in aneis + 1:
		var a := PI * k / aneis - PI * 0.5
		for s in lados + 1:
			var b := TAU * s / lados
			var d := Vector3(cos(a) * cos(b), sin(a), cos(a) * sin(b))
			_v.append(centro + giro * (d * raios))
			_n.append(giro * (d / raios).normalized())
			_c.append(Color(luz, luz, luz))
	var linha := lados + 1
	for k in aneis:
		for s in lados:
			var a := base + k * linha + s
			var b := a + linha
			_i.append_array([a, b + 1, b, a, a + 1, b + 1])


## Dente da ameia: um arco do anel entre dois raios.
func dente(raio_de: float, raio_ate: float, y0: float, y1: float, centro: float, meia: float, passos := 4) -> void:
	for k in passos:
		var a0 := centro - meia + 2.0 * meia * k / passos
		var a1 := centro - meia + 2.0 * meia * (k + 1) / passos
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var h0 := Vector3.UP * y0
		var h1 := Vector3.UP * y1
		quadro(d1 * raio_ate + h0, d0 * raio_ate + h0, d0 * raio_ate + h1, d1 * raio_ate + h1, 1.0, d1, d0)
		quadro(d0 * raio_de + h0, d1 * raio_de + h0, d1 * raio_de + h1, d0 * raio_de + h1, 0.55, -d0, -d1)
		quadro(d0 * raio_ate + h1, d0 * raio_de + h1, d1 * raio_de + h1, d1 * raio_ate + h1)
	for ponta: float in [-1.0, 1.0]:
		var d := Vector3(cos(centro + meia * ponta), 0, sin(centro + meia * ponta))
		var de := d * (raio_ate if ponta < 0.0 else raio_de)
		var ate := d * (raio_de if ponta < 0.0 else raio_ate)
		quadro(de + Vector3.UP * y0, ate + Vector3.UP * y0, ate + Vector3.UP * y1, de + Vector3.UP * y1, 0.75)


## Quadrilátero visto de fora no sentido anti-horário a partir do canto de baixo.
func quadro(a: Vector3, b: Vector3, c: Vector3, d: Vector3, luz := 1.0,
		na := Vector3.ZERO, nb := Vector3.ZERO) -> void:
	var face := (b - a).cross(d - a).normalized()
	var base := _v.size()
	for par in [[a, na], [b, nb], [c, nb], [d, na]]:
		_v.append(par[0])
		_n.append(par[1] if par[1] != Vector3.ZERO else face)
		_c.append(Color(luz, luz, luz))
	_i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


## Esculpe uma silhueta: contorno em XY que engorda para os dois lados até a
## espessura de `meia_espessura(ponto)`, em curva de elipse. O contorno corre no
## sentido anti-horário visto de +Z e não pode se cruzar.
func esculpir(contorno: PackedVector2Array, meia_espessura: Callable, chanfro: float) -> void:
	var total := contorno.size()
	var fora := PackedVector2Array()
	for k in total:
		var t := (contorno[(k + 1) % total] - contorno[k - 1]).normalized()
		fora.append(Vector2(t.y, -t.x))
	var dentro := PackedVector2Array()
	for k in total:
		dentro.append(contorno[k] - fora[k] * minf(chanfro, _ate_o_outro_lado(contorno, k, -fora[k]) * 0.40))
	# O recuo cruza a si mesmo nos cantos fechados; alisado, vira o dorso da peça.
	for volta in 6:
		var liso := dentro.duplicate()
		for k in total:
			liso[k] = dentro[k] * 0.5 + (dentro[k - 1] + dentro[(k + 1) % total]) * 0.25
		dentro = liso
	var tris := Geometry2D.triangulate_polygon(contorno)
	var recuos := [0.0, 0.04, 0.14, 0.32, 0.60, 1.0]
	for lado: float in [1.0, -1.0]:
		var base := _v.size()
		var inicio := _i.size()
		for recuo: float in recuos:
			for k in total:
				var p := contorno[k].lerp(dentro[k], recuo)
				_v.append(Vector3(p.x, p.y, meia_espessura.call(p) * sqrt(1.0 - (1.0 - recuo) * (1.0 - recuo)) * lado))
				_n.append(Vector3.ZERO)
				_c.append(Color.WHITE)
		for f in recuos.size() - 1:
			for k in total:
				var a := base + f * total + k
				var b := base + f * total + (k + 1) % total
				if lado > 0.0:
					_i.append_array([a, a + total, b + total, a, b + total, b])
				else:
					_i.append_array([a, b + total, a + total, a, b, b + total])
		var topo := base + (recuos.size() - 1) * total
		for t in range(0, tris.size(), 3):
			var x := contorno[tris[t]]
			# A face da frente do Godot é horária.
			var horario := (contorno[tris[t + 1]] - x).cross(contorno[tris[t + 2]] - x) < 0.0
			if horario == (lado > 0.0):
				_i.append_array([topo + tris[t], topo + tris[t + 1], topo + tris[t + 2]])
			else:
				_i.append_array([topo + tris[t], topo + tris[t + 2], topo + tris[t + 1]])
		for t in range(inicio, _i.size(), 3):
			var face := (_v[_i[t + 2]] - _v[_i[t]]).cross(_v[_i[t + 1]] - _v[_i[t]])
			for j in 3:
				_n[_i[t + j]] += face
		for k in range(base, _v.size()):
			_n[k] = _n[k].normalized() if k >= base + total else Vector3(fora[k - base].x, fora[k - base].y, 0.0)


## Barra reta, para a cruz do rei e a boca do cavalo. `abre` alarga a ponta.
func barra(centro: Vector3, tamanho: Vector3, base: Basis, luz := 1.0, abre := 0.0) -> void:
	var m := tamanho * 0.5
	var topo := m.x + abre
	var cantos := []
	for z: float in [m.z, -m.z]:
		for canto: Vector3 in [Vector3(-m.x, -m.y, z), Vector3(m.x, -m.y, z), Vector3(topo, m.y, z), Vector3(-topo, m.y, z)]:
			cantos.append(centro + base * canto)
	quadro(cantos[0], cantos[1], cantos[2], cantos[3], luz)
	quadro(cantos[5], cantos[4], cantos[7], cantos[6], luz)
	quadro(cantos[1], cantos[5], cantos[6], cantos[2], luz)
	quadro(cantos[4], cantos[0], cantos[3], cantos[7], luz)
	quadro(cantos[3], cantos[2], cantos[6], cantos[7], luz)
	quadro(cantos[4], cantos[5], cantos[1], cantos[0], luz)


static func suave(pontos: PackedVector2Array, passos: int, vivos: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var total := pontos.size()
	for k in total:
		var a := pontos[k]
		var b := pontos[(k + 1) % total]
		# Num canto vivo a curva não olha para o outro lado da aresta.
		var antes := a if k in vivos else pontos[k - 1]
		var depois := b if (k + 1) % total in vivos else pontos[(k + 2) % total]
		for s in passos:
			out.append(a.cubic_interpolate(b, antes, depois, float(s) / passos))
	return out


static func _curva(pontos: Array, passos: int) -> Array:
	var out := []
	for k in pontos.size() - 1:
		var antes: Vector3 = pontos[maxi(k - 1, 0)]
		var depois: Vector3 = pontos[mini(k + 2, pontos.size() - 1)]
		for s in passos:
			out.append((pontos[k] as Vector3).cubic_interpolate(pontos[k + 1], antes, depois, float(s) / passos))
	out.append(pontos[-1])
	return out


static func _ate_o_outro_lado(contorno: PackedVector2Array, k: int, dir: Vector2) -> float:
	var perto := 1.0
	var origem := contorno[k] + dir * 0.0005
	for j in contorno.size():
		if j == k or (j + 1) % contorno.size() == k:
			continue
		var bate: Variant = Geometry2D.segment_intersects_segment(origem, origem + dir, contorno[j], contorno[(j + 1) % contorno.size()])
		if bate != null:
			perto = minf(perto, origem.distance_to(bate))
	return perto
