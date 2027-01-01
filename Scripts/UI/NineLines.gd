extends RefCounted

## Lines without a recording yet: shown as text only. Once Audio/Voice/<key>.mp3 exists, move the
## line to CAPTIONS and Nine will speak it.
const TEXT_ONLY: Dictionary = {
	"trail-statue": "This is the old script. Someone left a message. It says: 'The door has been locked, and I stashed the two halves of the key in the cave, where I always hide things. Beware of the 2nd floor. I swear I hear voices up there...' That is all. The last word is a scratch.",
	"trail-damp": "Warning. The dampness in here is affecting the torches. You have half the light you had downstairs. Stay close. I hear whispering.",
	"trail-key-lower": "That is one half of a stone key. It opens nothing on its own. If the message is right, the other half is higher up. Past the second floor. Wonderful.",
	"trail-key-upper": "The other half. They fit together. Find the sealed door on this floor, and we can leave this hole behind.",
}

const CAPTIONS: Dictionary = {
	"grove-welcome": "Welcome to Green Grove. I'm Nine. Tap a portrait to open that cat's character menu. Check your weapons and equip your armor before you approach a slime.",
	"grove-search": "See those old paving stones? Use Search near them. I suspect someone buried supplies here.",
	"grove-loot": "The south gate needs a Power Cell. Keep the Data-Quartz from slimes and the Neon Rubies from savages. Open Ask Nine and choose Craft to check your progress.",
	"grove-gate": "The gate has no power. Collect six Data-Quartz from slimes and two Neon Rubies from savages. Use Rest to pass time until dark. Then open Ask Nine and choose Craft to build a Power Cell.",
	"grove-night": "It's dark. Look for savages in the clearings. Take the first one alone, and watch for pairs after that.",
	"grove-cave": "You found a cave entrance! Walk up to the opening and use Search again to enter.",
	"grove-unlock": "Install the Power Cell and travel to Fero Shaw?",
	"grove-ready": "You have enough gems. Open Ask Nine, choose Craft, and build a Power Cell. Take it to the south gate.",
	"cant-sleep-here": "You cannot rest here. Mostly because monsters will eat you.",
	"warning-about-to-die": "Warning. One or more party members are about to die. Suggest you heal or rest immediately.",
	"intro": "Status update. All systems online. Suggest you proceed with caution. Good luck. Have fun. Don't die.",
	"mask-collected": "Mask data collected. Try not to corrupt this batch. Processing your failures is exhausting.",
	"hostiles-ahead": "Detected major hostile lifeforms ahead. Try not to die.",
	"env-warning-exit-now": "Warning. Environmental instability detected. To continue living, advise finding an exit.",
	"night_enemies": "Night approaches. Enemies inbound.",
	"dungeon_over": "Well, I did not think we were going to make it out. Good job."
}
