extends RefCounted

## Each row pairs a seat with an action and two short lines for the field guide.
static func pages(stage: int, english: bool) -> Dictionary:
	if stage == 4:
		return {
			"title": "Lunar Laundry" if english else "달빛 세탁소",
			"headline": "Catch that sock! Either washer will do." if english else "양말을 잡아요! 세탁기는 어디든 좋아요.",
			"rows": [
				[0, "Hook the runaway sock",
					"Aim with the mouse and click (or press E) to reel it in.",
					"Once Legs locks the height, aim for the dryer and click (or press E)."],
				[2, "Read the wash tag",
					"At the washer, press Q or middle-click to send Arms the cycle count.",
					"At the dryer, match the height with Wheel / C / Space and click (or press E)."],
				[1, "Give it a spin",
					"Hold left click or E. Release at the count Legs sent.",
					"At the dryer, press Q or middle-click to send Legs the launch height."]
			] if english else [
				[0, "도망가는 양말 낚기",
					"마우스로 양말을 겨누고 좌클릭(또는 E)으로 낚아채요.",
					"다리가 높이를 고정하면 건조기 입구를 겨눠 좌클릭(또는 E)으로 쏴요."],
				[2, "세탁 횟수 읽어 주기",
					"세탁기 앞에서 Q나 휠클릭으로 몸통에게 세탁 횟수를 알려 줘요.",
					"건조기에선 휠·C·Space로 높이를 맞춘 뒤 좌클릭 / E로 고정해요."],
				[1, "세탁기 돌리기",
					"좌클릭이나 E를 꾹 눌렀다가 다리가 알려 준 횟수에서 놓아요.",
					"건조기 앞에선 Q나 휠클릭으로 다리에게 높이를 알려 줘요."]
			],
			"footer": "Legs, hold C on the suds. Arms, press Shift or right-click to block the brush!" if english else "비눗물에선 다리가 C를 꾹! 솔이 다가오면 몸통이 Shift / 우클릭으로 막아요.",
		}
	if stage == 3:
		return {
			"title": "Orbital Port" if english else "궤도 우주항",
			"headline": "Tune both antennas, then head to Dock Control." if english else "안테나 두 곳을 맞추고 접안 관제소로 가요.",
			"rows": [
				[0, "Call out the symbol",
					"Press Q or middle-click to show Arms which symbol to aim for.",
					"Once the dial starts, left-click or press E as the light enters green."],
				[1, "Aim the antenna",
					"Hold left click or E. Release on the right symbol.",
					"Crossing a bridge? Press Shift or right-click just before the jets fire."],
				[2, "Time the thrust",
					"After Head locks on, your light runs the other way.",
					"Left-click or press E in the green. Hold C on bridges to stick to the deck."]
			] if english else [
				[0, "별 모양 알려 주기",
					"Q나 휠클릭으로 몸통에게 어떤 모양을 찾을지 알려 줘요.",
					"계기판이 돌기 시작하면 불빛이 초록 칸에 올 때 좌클릭 / E를 눌러요."],
				[1, "안테나 맞추기",
					"좌클릭이나 E를 꾹 눌렀다가 머리가 보낸 모양에서 놓아요.",
					"다리를 건널 땐 분사 직전에 Shift / 우클릭으로 보호막을 켜요."],
				[2, "추진 타이밍 잡기",
					"머리가 신호를 잡으면 이번엔 불빛이 반대로 돌아요.",
					"초록 칸에서 좌클릭 / E를 눌러요. 다리를 건널 땐 C로 발을 붙여요."]
			],
			"footer": "Take the outer bridges. Portrait flashing? Press Space to balance!" if english else "바깥쪽 다리로 건너요. 내 얼굴이 빛나면 Space로 균형을 잡아요.",
		}
	return {
		"title": "Frost Depot" if english else "냉동 물류센터",
		"headline": "Step on each yellow pad. Lift, regulator, freezer!" if english else "노란 발판을 따라 인양기, 조절기, 냉동고 순으로 가요.",
		"rows": [
			[0, "Call out the height",
				"Press Q or middle-click to send Legs the height. Wait for the pipe number.",
				"Scroll the wheel (or A / D) to pick that pipe, then left-click or E to start."],
			[2, "Stop at the right height",
				"Scroll the wheel (or hold C for low, Space for high) to set the lift.",
				"Left-click or press E to stop, then Q or middle-click to send the pressure."],
			[1, "Set the pressure",
				"Hold left click or E. Release at the set pressure.",
				"Send Head the pipe number with Q / middle-click. Shift or right-click cools cargo."]
		] if english else [
			[0, "높이 알려 주기",
				"Q나 휠클릭으로 다리에게 높이를 알려 주고 몸통의 배관 번호를 기다려요.",
				"마우스 휠(또는 A / D)로 번호를 고르고 좌클릭 / E로 가동해요."],
			[2, "높이에 맞춰 멈추기",
				"마우스 휠(또는 C 아래 / Space 위)로 승강기 높이를 맞춰요.",
				"좌클릭 / E로 멈춘 뒤 Q나 휠클릭으로 몸통에게 압력을 알려 줘요."],
			[1, "압력 맞추기",
				"좌클릭이나 E를 꾹 눌렀다가 다리가 알려 준 압력에서 놓아요.",
				"Q나 휠클릭으로 배관 번호를 보내요. 화물은 Shift / 우클릭으로 식혀요."]
		],
		"footer": "Hold C to duck under vents. Portrait flashing? Press Space to balance!" if english else "냉기가 뿜어져 나오면 C로 숙여요. 내 얼굴이 빛나면 Space로 균형을 잡아요.",
	}
