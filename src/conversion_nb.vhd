-- ============================================================
-- CONVERSION IMAGE COULEUR -> NOIR & BLANC (sans contours)
--
-- Reutilise le MATRICAGE : la luminance Y est exactement
-- l'image en niveaux de gris. On la recopie sur R, G et B.
--
--   nb_en = '1' : sortie R = G = B = Y   (image N/B)
--   nb_en = '0' : sortie = image couleur d'origine (bypass)
--
-- Latence = 3 coups d'horloge dans les deux modes,
-- synchros retardees d'autant.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity CONVERSION_NB is
    generic (
        W : positive := 8
    );
    port (
        clk     : in  STD_LOGIC;
        reset   : in  STD_LOGIC;
        nb_en   : in  STD_LOGIC;                        -- '1' = noir et blanc
        -- entree couleur
        r_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        g_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        b_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        de_in   : in  STD_LOGIC;
        hs_in   : in  STD_LOGIC;
        vs_in   : in  STD_LOGIC;
        -- sortie
        r_out   : out STD_LOGIC_VECTOR(W-1 downto 0);
        g_out   : out STD_LOGIC_VECTOR(W-1 downto 0);
        b_out   : out STD_LOGIC_VECTOR(W-1 downto 0);
        de_out  : out STD_LOGIC;
        hs_out  : out STD_LOGIC;
        vs_out  : out STD_LOGIC
    );
end entity CONVERSION_NB;

architecture RTL of CONVERSION_NB is

    component MATRICAGE is
        generic ( W : positive := 8 );
        port (
            clk, reset         : in  STD_LOGIC;
            r_in, g_in, b_in   : in  STD_LOGIC_VECTOR(W-1 downto 0);
            de_in, hs_in, vs_in: in  STD_LOGIC;
            y_out              : out STD_LOGIC_VECTOR(W-1 downto 0);
            ry_out, by_out     : out STD_LOGIC_VECTOR(W downto 0);
            de_out, hs_out, vs_out : out STD_LOGIC
        );
    end component;

    type t_pipe is array (0 to 2) of STD_LOGIC_VECTOR(W-1 downto 0);
    signal r_d, g_d, b_d : t_pipe;              -- couleur retardee (bypass)
    signal nb_d          : STD_LOGIC_VECTOR(2 downto 0);
    signal y             : STD_LOGIC_VECTOR(W-1 downto 0);

begin

    U_MAT : MATRICAGE
        generic map ( W => W )
        port map (
            clk => clk, reset => reset,
            r_in => r_in, g_in => g_in, b_in => b_in,
            de_in => de_in, hs_in => hs_in, vs_in => vs_in,
            y_out => y, ry_out => open, by_out => open,
            de_out => de_out, hs_out => hs_out, vs_out => vs_out
        );

    -- retard de la couleur d'origine pour le mode bypass
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r_d  <= (others => (others => '0'));
                g_d  <= (others => (others => '0'));
                b_d  <= (others => (others => '0'));
                nb_d <= (others => '0');
            else
                r_d  <= r_in & r_d(0 to 1);
                g_d  <= g_in & g_d(0 to 1);
                b_d  <= b_in & b_d(0 to 1);
                nb_d <= nb_d(1 downto 0) & nb_en;
            end if;
        end if;
    end process;

    r_out <= y when nb_d(2) = '1' else r_d(2);
    g_out <= y when nb_d(2) = '1' else g_d(2);
    b_out <= y when nb_d(2) = '1' else b_d(2);

end architecture RTL;
