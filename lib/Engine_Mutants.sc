// Engine_Mutants -- eight soft voices, a strip for each creature, and a large room.
//
// Which notes are sung is worked out by the script (lib/song.lua). Here a note
// is one synth: it goes to the strip of its creature, and from there dry and to
// the room. Only UGens that come with SuperCollider.
//
//   note(i, voice, hz1, hz2, hz3, velocity, attack, release, light, seconds)
//                          creature i (1 to 9) sings; hz 0: no such note. A held
//                          voice lets go of the note before, a struck one lets it
//                          ring
//   hush(i, seconds)       it falls silent
//   level(i, x)  pan(i, x)  front(i, x)     0 to 1; -1 to 1; 1 in front, 0 among
//   key_on(id, voice, hz, velocity, attack, release, light)  key_off(id)
//   keys_off()  keys_level(x)  bend(ratio)  vibrato(x)
//   tone(hz)  warm(x)  space(x)  long(s)  shimmer(x)  echo(x)  echo_time(s)  amp(x)
//
// voices: 1 deep  2 pad  3 choir  4 wind  5 flute  6 glass  7 bell  8 harp

Engine_Mutants : CroneEngine {
	classvar <names = #[\deep, \pad, \choir, \wind, \flute, \glass, \bell, \harp];
	var notesG, stripsG, strips, buses, dry, wet, fx, singing, keys, order, hand;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	// a voice that is held: func is given its three notes in Hz (0: none), a level
	// for each, its light, its envelope
	*held { arg name, curve, func;
		^SynthDef(("mutants_" ++ name).asSymbol, {
			var hz = [\hz1.kr(220), \hz2.kr(0), \hz3.kr(0)];
			var light = \light.kr(0.5), vel = \vel.kr(0.7);
			var on = \gate.kr(1) * (Sweep.kr(Impulse.kr(0)) < \dur.kr(4));
			// the impulse: closed before its first block, a gate would never have
			// opened, and the synth would stay for ever
			var env = EnvGen.kr(Env.asr(\attack.kr(0.5), 1, \release.kr(2), curve), on + Impulse.kr(0), doneAction: 2);
			var slide = \bend.kr(1).lag(0.03) * (1 + (SinOsc.kr(5.1, Rand(0, 6)) * \vibrato.kr(0).lag(0.1) * 0.008));
			var sig = func.(hz.max(20) * slide, hz > 20, light, env);
			Out.ar(\out.kr(0), sig * env * vel.linlin(0, 1, 0.3, 1));
		})
	}

	// one that is struck and dies away
	*struck { arg name, func;
		^SynthDef(("mutants_" ++ name).asSymbol, {
			var hz = \hz1.kr(220) * \bend.kr(1).lag(0.03) * (1 + (SinOsc.kr(5.1, Rand(0, 6)) * \vibrato.kr(0).lag(0.1) * 0.008));
			var light = \light.kr(0.5), vel = \vel.kr(0.7), ring = \release.kr(3);
			// what is high dies sooner
			var secs = ring * (330 / hz).clip(0.3, 1.6).sqrt;
			var env = EnvGen.kr(Env.perc(\attack.kr(0.004), secs, 1, -5), doneAction: 2);
			var off = EnvGen.kr(Env.asr(0, 1, \let.kr(0.4), -3), \gate.kr(1) + Impulse.kr(0));
			Out.ar(\out.kr(0), func.(hz, light, env, secs, vel) * env * off * vel.linlin(0, 1, 0.25, 1));
		})
	}

	*defs {
		var sides = [-1, 1];
		^[
			// a round bass: a sine, its octave, and enough of a saw for small speakers
			this.held(\deep, \sin, { arg hz, on, light, env;
				var h = hz[0];
				sides.collect { |s|
					var x = SinOsc.ar(h * (1 + (s * 0.0006)));
					x = x + SinOsc.ar(h * 2, 0, 0.16 + (light * 0.2));
					x = x + (LPF.ar(VarSaw.ar(h * (1 + (s * 0.002)), Rand(0, 1), 0.4), h * (2.2 + (light * 5))) * 0.35);
					x * LFNoise2.kr(0.25).range(0.82, 1)
				} * 0.25
			}),

			// wide saws behind a slow filter
			this.held(\pad, \sin, { arg hz, on, light, env;
				var cut = (hz[0] * (1.6 + (light * 6)) * LFNoise2.kr(0.13).range(0.75, 1.35) * env.linlin(0, 1, 0.55, 1)).clip(160, 6500);
				sides.collect { |s|
					var x = hz.collect { |h, i|
						var w = LFNoise2.kr(0.17).range(0.1, 0.35);
						(VarSaw.ar(h * (1 + (s * 0.0017) + (LFNoise2.kr(0.3) * 0.0012)), Rand(0, 1), w)
							+ VarSaw.ar(h * (1 - (s * 0.0026)), Rand(0, 1), w, 0.7)) * on[i] * [1, 0.8, 0.65][i]
					}.sum;
					LPF.ar(LPF.ar(x, cut), cut * 1.6)
				} * 0.1
			}),

			// a few people who sing oo, and aah the brighter they are
			this.held(\choir, \sin, { arg hz, on, light, env;
				var open = (light * 0.75 + (LFNoise2.kr(0.2) * 0.14) + (env * 0.12)).clip(0, 1);
				var vowel = [[320, 620], [760, 1120], [2300, 2650]].collect { |v| open.linexp(0, 1, v[0], v[1]) };
				var air = PinkNoise.ar(0.05 + (light * 0.05));
				sides.collect { |s|
					var x = hz.collect { |h, i|
						var sing = Line.kr(0, 1, 1.6);
						2.collect { |n|
							var wave = SinOsc.kr(Rand(4.2, 5.4), Rand(0, 6)) * 0.0035 * sing;
							Saw.ar(h * (1 + wave + (LFNoise2.kr(1.3) * 0.0022) + (s * [0.0011, -0.0018][n])))
						}.sum * on[i] * [1, 0.75, 0][i]
					}.sum;
					var body = LPF.ar(x, hz[0] * 1.3) * 0.5;
					x = x + air;
					body + (BPF.ar(x, vowel[0], 0.22) * 1.5) + (BPF.ar(x, vowel[1], 0.16) * 0.8) + (BPF.ar(x, vowel[2], 0.12) * (0.15 + (light * 0.6)))
				} * 0.2
			}),

			// air that finds a note
			this.held(\wind, \sin, { arg hz, on, light, env;
				var h = hz[0];
				sides.collect { |s|
					var n = PinkNoise.ar, blow = LFNoise2.kr(0.35).range(0.45, 1);
					var x = BPF.ar(n, h * (1 + (LFNoise2.kr(0.5) * 0.003)), 0.012) * 9;
					x = x + (BPF.ar(n, h * 2, 0.014) * (1.5 + (light * 3.5)));
					x = x + (BPF.ar(n, h * 1.5, 0.02) * 1.6);
					(x + (BPF.ar(n, h * (1.5 + (light * 2)) * blow, 0.9) * 0.35)) * blow
				} * 1
			}),

			this.held(\flute, \sin, { arg hz, on, light, env;
				var h = hz[0];
				var late = EnvGen.kr(Env([0, 0, 1], [0.25, 0.7]));
				var wave = SinOsc.kr(Rand(4.4, 5.2)) * late;
				var f = h * (1 + (wave * 0.0035) + (LFNoise2.kr(2) * 0.0012));
				var x = SinOsc.ar(f) + SinOsc.ar(f * 2, 0, 0.1 + (light * 0.22)) + SinOsc.ar(f * 3, 0, 0.03 + (light * 0.09));
				var puff = EnvGen.kr(Env([0, 1, 0.3], [0.04, 0.25]));
				x = x * (1 + (wave * 0.09));
				sides.collect { |s| x + (BPF.ar(PinkNoise.ar, f * (1 + (s * 0.004)), 0.07) * (1.1 + light) * puff) } * 0.125
			}),

			// the rim of a glass
			this.held(\glass, \sin, { arg hz, on, light, env;
				var h = hz[0];
				var turn = SinOsc.kr(Rand(1.6, 3.2), Rand(0, 6)).range(0.78, 1);
				sides.collect { |s|
					var x = SinOsc.ar(h * (1 + (s * 0.0007)), Rand(0, 6));
					x = x + SinOsc.ar(h * 2.001, 0, 0.05 + (light * 0.13)) + SinOsc.ar(h * 3.003, 0, light * 0.07);
					x * turn
				} * 0.115
			}),

			// a music box, with a soft hammer
			this.struck(\bell, { arg hz, light, env, secs, vel;
				var part = [1, 2, 3.01, 4.17, 5.43], much = [1, 0.28, 0.16, 0.09, 0.05], die = [1, 0.6, 0.35, 0.2, 0.12];
				sides.collect { |s|
					part.collect { |p, i|
						var f = hz * p * (1 + (s * 0.0006));
						var a = much[i] * if(i == 0) { 1 } { light.linlin(0, 1, 0.35, 1.8) * vel.linlin(0, 1, 0.5, 1) };
						SinOsc.ar(f.min(15000), 0, a * EnvGen.kr(Env.perc(0, secs * die[i], 1, -4)))
					}.sum
				} * 0.2
			}),

			// gut strings
			this.struck(\harp, { arg hz, light, env, secs, vel;
				var pick = LPF.ar(WhiteNoise.ar, (hz * (3 + (light * 9) + (vel * 3))).clip(400, 11000));
				sides.collect { |s|
					var x = Pluck.ar(pick, Impulse.kr(0), 0.06, (hz * (1 + (s * 0.0008))).reciprocal, secs * 1.5, light.linlin(0, 1, 0.5, 0.16));
					LPF.ar(LeakDC.ar(x), (hz * (6 + (light * 12))).clip(800, 12000)) + SinOsc.ar(hz, 0, 0.14)
				} * 0.55
			}),

			// a creature's strip: those in front are nearer, and less in the room
			SynthDef(\mutants_strip, {
				var x = In.ar(\in.kr(0), 2), front = \front.kr(0).lag(0.3);
				x = LPF.ar(x, \tone.kr(6000).lag(0.1).clip(200, 18000));
				x = x * \level.kr(0.8).lag(0.06).squared * front.linlin(0, 1, 0.8, 1.35);
				x = Balance2.ar(x[0], x[1], \pan.kr(0).lag(0.2));
				Out.ar(\dry.kr(0), x * front.linlin(0, 1, 0.7, 1));
				Out.ar(\wet.kr(0), x * front.linlin(0, 1, 1, 0.75));
			}),

			// the echo, the room, and what is done to all of it
			SynthDef(\mutants_room, {
				var dry = In.ar(\dry.kr(0), 2), wet = In.ar(\wet.kr(0), 2);
				var space = \space.kr(0.55).lag(0.1), long = \long.kr(9).lag(0.3), warm = \warm.kr(0.35).lag(0.1);
				var ms = [71.9, 79.7, 90.3, 101.3, 112.9, 123.7, 136.1, 148.7] / 1000;
				var echo, in, up, tank, mean, x, gain;
				echo = HPF.ar(LPF.ar(wet, 2600), 180);
				// the second side a third later than the first
				echo = [0.75, 1].collect { |k, i| CombC.ar(echo[i] + (echo[1 - i] * 0.4), 4, (\echo_time.kr(1).lag(0.3) * k).clip(0.05, 4), 7) };
				echo = echo * \echo.kr(0.25).lag(0.1).squared * 0.9;
				in = HPF.ar(wet + echo, 110);
				up = PitchShift.ar(in.sum, 0.22, 2, 0.004, 0.06);
				in = DelayN.ar(in + (LPF.ar(up, 5000) * \shimmer.kr(0.2).lag(0.1) * 0.7), 0.03, 0.026);
				in = [[0.0137, 0.0199, 0.0313, 0.0421], [0.0149, 0.0217, 0.0293, 0.0443]].collect { |t, i|
					t.inject(in[i], { |a, d| AllpassC.ar(a, 0.05, d, 1.1) })
				};
				// eight long corridors that give to each other; nothing is lost there but
				// what each takes away, the highs first
				tank = LocalIn.ar(8) + in.dup(4).flat;
				tank = ms.collect { |t, i|
					DelayC.ar(tank[i], 0.2, t - ControlDur.ir + (SinOsc.kr(0.11 + (i * 0.037), i) * 0.0005))
				};
				tank = tank.collect { |a, i|
					LeakDC.ar(OnePole.ar(a, 0.28)) * (10 ** (-3 * ms[i] / long))
				};
				mean = tank.sum * 0.25;
				LocalOut.ar(tank.collect { |a| a - mean });
				wet = [tank[0] - tank[3] + tank[4] - tank[7], tank[1] - tank[2] + tank[5] - tank[6]] * 0.5;
				wet = HPF.ar(wet, 90) * (long.reciprocal.sqrt * 2.2 / (1 + (\shimmer.kr * 0.5)));
				x = (dry * (1 - (space * 0.55))) + (wet * space * 1.5) + echo;
				// an old tape: it is never quite straight, and it rounds what is loud
				x = DelayC.ar(x, 0.05, 0.015 + ((SinOsc.kr(0.41, 0, 0.0005) + LFNoise2.kr(1.7, 0.00022)) * warm));
				gain = 1 + (warm * 1.8);
				x = (x * gain).tanh / (gain ** 0.75);
				x = LeakDC.ar(x) * \amp.kr(1).lag(0.05);
				Out.ar(\out.kr(0), Limiter.ar(x, 0.89, 0.01));
			})
		]
	}

	alloc {
		var s = context.server;
		Engine_Mutants.defs.do(_.add);
		dry = Bus.audio(s, 2);
		wet = Bus.audio(s, 2);
		buses = Array.fill(10, { Bus.audio(s, 2) });
		singing = Array.fill(9, { List.new });
		keys = IdentityDictionary.new;
		order = List.new;
		hand = IdentityDictionary[\bend -> 1, \vibrato -> 0];
		s.sync;
		notesG = Group.head(context.xg);
		stripsG = Group.after(notesG);
		strips = buses.collect { |b, i| Synth.tail(stripsG, \mutants_strip, [\in, b, \dry, dry, \wet, wet, \front, if(i == 9) { 1 } { 0 }]) };
		fx = Synth.after(stripsG, \mutants_room, [\dry, dry, \wet, wet, \out, context.out_b]);
		s.sync;

		this.addCommand("note", "iifffffffff", { arg msg;
			var i = msg[1].asInteger - 1, voice = msg[2].asInteger, list = singing[i], held = voice < 7, x;
			if(held) { this.prRelease(list) };
			// never more than five that ring: the oldest fades
			while { list.size >= 5 } { list.removeAt(0).set(\release, 0.15, \let, 0.15, \gate, 0) };
			x = Synth.tail(notesG, ("mutants_" ++ names[voice - 1]).asSymbol, [
				\out, buses[i], \hz1, msg[3], \hz2, msg[4], \hz3, msg[5], \vel, msg[6],
				\attack, msg[7], \release, msg[8], \light, msg[9], \dur, msg[10]
			]);
			this.prWatch(x, list);
		});
		this.addCommand("hush", "if", { arg msg;
			var list = singing[msg[1].asInteger - 1];
			list.do { |x| x.set(\release, msg[2], \let, msg[2], \gate, 0) };
			list.clear;
		});
		[\level, \pan, \front].do { |k|
			this.addCommand(k, "if", { arg msg; strips[msg[1].asInteger - 1].set(k, msg[2]) });
		};

		this.addCommand("key_on", "iifffff", { arg msg;
			var id = msg[1].asInteger, voice = msg[2].asInteger, x;
			this.prKeyOff(id);
			while { order.size >= 6 } { this.prKeyOff(order.first) };
			x = Synth.tail(notesG, ("mutants_" ++ names[voice - 1]).asSymbol, [
				\out, buses[9], \hz1, msg[3], \hz2, 0, \hz3, 0, \vel, msg[4], \attack, msg[5], \release, msg[6], \light, msg[7], \dur, 1e6
			] ++ hand.getPairs);
			x.onFree { if(keys[id] === x) { keys.removeAt(id); order.remove(id) } };
			keys[id] = x;
			order.add(id);
		});
		this.addCommand("key_off", "i", { arg msg; this.prKeyOff(msg[1].asInteger) });
		this.addCommand("keys_off", "", { order.copy.do { |id| this.prKeyOff(id) } });
		this.addCommand("keys_level", "f", { arg msg; strips[9].set(\level, msg[1]) });
		[\bend, \vibrato].do { |k|
			this.addCommand(k, "f", { arg msg; hand[k] = msg[1]; keys.do { |x| x.set(k, msg[1]) } });
		};

		this.addCommand("tone", "f", { arg msg; stripsG.set(\tone, msg[1]) });
		[\warm, \space, \long, \shimmer, \echo, \echo_time, \amp].do { |k|
			this.addCommand(k, "f", { arg msg; fx.set(k, msg[1]) });
		};
	}

	prRelease { arg list;
		list.do { |x| x.set(\gate, 0) };
		list.clear;
	}

	// a synth that has ended is forgotten
	prWatch { arg x, list;
		list.add(x);
		x.onFree { list.remove(x) };
	}

	prKeyOff { arg id;
		keys[id] !? { keys[id].set(\gate, 0); keys.removeAt(id) };
		order.remove(id);
	}

	free {
		[notesG, stripsG, fx].do { |x| x !? { x.free } };
		([dry, wet] ++ buses).do { |b| b !? { b.free } };
	}
}
