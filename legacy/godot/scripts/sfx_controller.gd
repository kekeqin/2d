extends AudioStreamPlayer


var sfx := {}


func setup() -> void:
	sfx["measure"] = make_tone(520.0, 0.08, 0.16)
	sfx["interact"] = make_tone(360.0, 0.06, 0.13)
	sfx["door"] = make_tone(220.0, 0.14, 0.14)
	sfx["slice"] = make_tone(760.0, 0.18, 0.12)
	sfx["evidence"] = make_tone(620.0, 0.12, 0.15)
	sfx["warning"] = make_tone(150.0, 0.2, 0.18)


func make_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var envelope := 1.0 - float(i) / float(sample_count)
		var raw := sin(TAU * freq * float(i) / float(sample_rate)) * envelope * volume
		var sample := int(clamp(raw, -1.0, 1.0) * 32767.0)
		if sample < 0:
			sample += 65536
		data[i * 2] = sample & 0xff
		data[i * 2 + 1] = (sample >> 8) & 0xff
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func play_sfx(name: String) -> void:
	if not sfx.has(name):
		return
	stop()
	stream = sfx[name]
	play()
