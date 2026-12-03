using Carol.Utils.Render;
using Carol.Utils.Assets;

namespace Carol.Characters {

    public class Npc : Character {
        public const string DEFAULT_SPRITE = "anim/carol.png";

        /** Script run when the player talks to this NPC (without `.lua`), or null. */
        public string? script { get; set; }

        public Npc(Renderer renderer, string id, string? sprite_path) throws AssetError {
            base(renderer, id, sprite_path ?? DEFAULT_SPRITE);
        }
    }
}
