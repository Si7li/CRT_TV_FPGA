-- ============================================================
-- VGA_MIRE : generateur de synchro VGA 640x480 @ 60 Hz + mire
--
-- Horloge pixel 25 MHz (norme : 25.175 MHz, les ecrans
-- acceptent sans probleme).
--   H : 640 actifs, 16 palier avant, 96 synchro, 48 palier arriere = 800
--   V : 480 actives, 10 palier avant, 2 synchro, 33 palier arriere = 525
--   Synchros actives bas.
--
-- Mire :
--   lignes   0..319 : 8 barres de couleur (blanc, jaune, cyan,
--                     vert, magenta, rouge, bleu, noir)
--   lignes 320..359 : rampe de rouge
--   lignes 360..399 : rampe de vert
--   lignes 400..439 : rampe de bleu
--   lignes 440..479 : rampe de gris
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity VGA_MIRE is
    port (
        clk   : in  STD_LOGIC;                      -- 25 MHz
        reset : in  STD_LOGIC;
        r, g, b : out STD_LOGIC_VECTOR(7 downto 0);
        de    : out STD_LOGIC;                      -- pixel actif
        hs    : out STD_LOGIC;                      -- actif bas
        vs    : out STD_LOGIC;                      -- actif bas
        h_cnt : out STD_LOGIC_VECTOR(9 downto 0);   -- position (avant registre de sortie)
        v_cnt : out STD_LOGIC_VECTOR(9 downto 0)
    );
end entity VGA_MIRE;

architecture RTL of VGA_MIRE is

    constant H_ACT : natural := 640;
    constant H_FP  : natural := 16;
    constant H_SY  : natural := 96;
    constant H_TOT : natural := 800;
    constant V_ACT : natural := 480;
    constant V_FP  : natural := 10;
    constant V_SY  : natural := 2;
    constant V_TOT : natural := 525;

    signal h : natural range 0 to H_TOT - 1 := 0;
    signal v : natural range 0 to V_TOT - 1 := 0;

    signal r_r, g_r, b_r : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal de_r : STD_LOGIC := '0';
    signal hs_r : STD_LOGIC := '1';
    signal vs_r : STD_LOGIC := '1';

begin

    process (clk)
        variable rampe : unsigned(7 downto 0);
        variable prod  : unsigned(17 downto 0);
        variable rr, gg, bb : unsigned(7 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                h <= 0; v <= 0;
                r_r <= (others => '0'); g_r <= (others => '0'); b_r <= (others => '0');
                de_r <= '0'; hs_r <= '1'; vs_r <= '1';
            else
                -- compteurs
                if h = H_TOT - 1 then
                    h <= 0;
                    if v = V_TOT - 1 then v <= 0; else v <= v + 1; end if;
                else
                    h <= h + 1;
                end if;

                -- synchros
                if h >= H_ACT + H_FP and h < H_ACT + H_FP + H_SY then
                    hs_r <= '0';
                else
                    hs_r <= '1';
                end if;
                if v >= V_ACT + V_FP and v < V_ACT + V_FP + V_SY then
                    vs_r <= '0';
                else
                    vs_r <= '1';
                end if;

                -- mire
                prod  := to_unsigned(h, 10) * to_unsigned(205, 8);   -- h * 256 / 640
                rampe := prod(16 downto 9);
                rr := (others => '0'); gg := (others => '0'); bb := (others => '0');
                if h < H_ACT and v < V_ACT then
                    de_r <= '1';
                    if v < 320 then
                        case h / 80 is
                            when 0 => rr := x"FF"; gg := x"FF"; bb := x"FF";   -- blanc
                            when 1 => rr := x"FF"; gg := x"FF";                 -- jaune
                            when 2 =>              gg := x"FF"; bb := x"FF";   -- cyan
                            when 3 =>              gg := x"FF";                 -- vert
                            when 4 => rr := x"FF";              bb := x"FF";   -- magenta
                            when 5 => rr := x"FF";                              -- rouge
                            when 6 =>                           bb := x"FF";   -- bleu
                            when others => null;                                -- noir
                        end case;
                    elsif v < 360 then
                        rr := rampe;
                    elsif v < 400 then
                        gg := rampe;
                    elsif v < 440 then
                        bb := rampe;
                    else
                        rr := rampe; gg := rampe; bb := rampe;
                    end if;
                else
                    de_r <= '0';
                end if;
                r_r <= std_logic_vector(rr);
                g_r <= std_logic_vector(gg);
                b_r <= std_logic_vector(bb);
            end if;
        end if;
    end process;

    r <= r_r; g <= g_r; b <= b_r;
    de <= de_r; hs <= hs_r; vs <= vs_r;
    h_cnt <= std_logic_vector(to_unsigned(h, 10));
    v_cnt <= std_logic_vector(to_unsigned(v, 10));

end architecture RTL;
