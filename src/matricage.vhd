-- ============================================================
-- MATRICAGE : R,G,B -> Y, R-Y, B-Y
--
--   Y   = 0.299 R + 0.587 G + 0.114 B
--       ~ (77 R + 150 G + 29 B + 128) / 256   (77+150+29 = 256)
--   R-Y = R - Y   (signe, W+1 bits)
--   B-Y = B - Y   (signe, W+1 bits)
--
-- Pipeline 3 etages, latence = 3 coups d'horloge.
-- Les signaux de synchro (de, hsync, vsync) sont retardes
-- de la meme latence pour rester alignes avec les pixels.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity MATRICAGE is
    generic (
        W : positive := 8                               -- largeur d'une composante
    );
    port (
        clk     : in  STD_LOGIC;
        reset   : in  STD_LOGIC;                        -- synchrone, actif haut
        -- entree
        r_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        g_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        b_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        de_in   : in  STD_LOGIC;                        -- pixel actif
        hs_in   : in  STD_LOGIC;
        vs_in   : in  STD_LOGIC;
        -- sortie
        y_out   : out STD_LOGIC_VECTOR(W-1 downto 0);   -- luminance
        ry_out  : out STD_LOGIC_VECTOR(W downto 0);     -- R-Y (signe)
        by_out  : out STD_LOGIC_VECTOR(W downto 0);     -- B-Y (signe)
        de_out  : out STD_LOGIC;
        hs_out  : out STD_LOGIC;
        vs_out  : out STD_LOGIC
    );
end entity MATRICAGE;

architecture RTL of MATRICAGE is

    constant KR : unsigned(7 downto 0) := to_unsigned(77, 8);
    constant KG : unsigned(7 downto 0) := to_unsigned(150, 8);
    constant KB : unsigned(7 downto 0) := to_unsigned(29, 8);

    -- etage 1 : produits
    signal pr1, pg1, pb1 : unsigned(W+7 downto 0);
    signal r1, b1        : unsigned(W-1 downto 0);

    -- etage 2 : somme -> Y
    signal y2            : unsigned(W-1 downto 0);
    signal r2, b2        : unsigned(W-1 downto 0);

    -- etage 3 : differences
    signal y3            : unsigned(W-1 downto 0);
    signal ry3, by3      : signed(W downto 0);

    -- ligne a retard des synchros (3 etages)
    signal de_d, hs_d, vs_d : STD_LOGIC_VECTOR(2 downto 0);

begin

    process (clk)
        variable somme : unsigned(W+9 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                pr1 <= (others => '0'); pg1 <= (others => '0'); pb1 <= (others => '0');
                r1  <= (others => '0'); b1  <= (others => '0');
                y2  <= (others => '0'); r2  <= (others => '0'); b2 <= (others => '0');
                y3  <= (others => '0');
                ry3 <= (others => '0'); by3 <= (others => '0');
                de_d <= (others => '0'); hs_d <= (others => '0'); vs_d <= (others => '0');
            else
                -- etage 1
                pr1 <= unsigned(r_in) * KR;
                pg1 <= unsigned(g_in) * KG;
                pb1 <= unsigned(b_in) * KB;
                r1  <= unsigned(r_in);
                b1  <= unsigned(b_in);

                -- etage 2 : arrondi (+128) puis division par 256
                somme := resize(pr1, W+10) + resize(pg1, W+10) + resize(pb1, W+10) + 128;
                y2 <= somme(W+7 downto 8);
                r2 <= r1;
                b2 <= b1;

                -- etage 3
                y3  <= y2;
                ry3 <= signed(resize(r2, W+1)) - signed(resize(y2, W+1));
                by3 <= signed(resize(b2, W+1)) - signed(resize(y2, W+1));

                -- synchros
                de_d <= de_d(1 downto 0) & de_in;
                hs_d <= hs_d(1 downto 0) & hs_in;
                vs_d <= vs_d(1 downto 0) & vs_in;
            end if;
        end if;
    end process;

    y_out  <= std_logic_vector(y3);
    ry_out <= std_logic_vector(ry3);
    by_out <= std_logic_vector(by3);
    de_out <= de_d(2);
    hs_out <= hs_d(2);
    vs_out <= vs_d(2);

end architecture RTL;
