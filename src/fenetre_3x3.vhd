-- ============================================================
-- FENETRE_3X3 : fenetre glissante 3x3 sur un flux video
--
-- Deux memoires de ligne gardent les 2 lignes precedentes.
-- A chaque pixel actif (de = '1') de colonne x, ligne y :
--
--        p(0,0) p(0,1) p(0,2)     <- ligne y-2, colonnes x-2, x-1, x
--        p(1,0) p(1,1) p(1,2)     <- ligne y-1
--        p(2,0) p(2,1) p(2,2)     <- ligne y   (p(2,2) = pixel entrant)
--
-- La fenetre (centree sur x-1, y-1) sort 1 clk plus tard, avec
-- les synchros retardees d'autant et la position (x, y) du pixel
-- entrant. y repart de 0 pendant vsync.
-- Memoires de ligne en LUT (distribuees) : les blocs RAM sont
-- pris par la photo sur la Nexys 3.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity FENETRE_3X3 is
    generic (
        W        : positive := 8;
        LARG_MAX : positive := 640;         -- pixels actifs par ligne (max)
        VS_ACTIF : STD_LOGIC := '0'         -- niveau actif de vsync
    );
    port (
        clk    : in  STD_LOGIC;
        reset  : in  STD_LOGIC;
        pix    : in  STD_LOGIC_VECTOR(W-1 downto 0);
        de, hs, vs : in STD_LOGIC;
        -- fenetre, ligne par ligne : f0 = ligne y-2, f1 = y-1, f2 = y
        -- chaque vecteur = colonne x-2 (poids forts) & x-1 & x (poids faibles)
        f0, f1, f2 : out STD_LOGIC_VECTOR(3*W-1 downto 0);
        x_out  : out natural range 0 to LARG_MAX;
        y_out  : out natural range 0 to 2047;
        de_o, hs_o, vs_o : out STD_LOGIC
    );
end entity FENETRE_3X3;

architecture RTL of FENETRE_3X3 is

    type t_ligne is array (0 to LARG_MAX-1) of STD_LOGIC_VECTOR(W-1 downto 0);
    signal lb1 : t_ligne := (others => (others => '0'));   -- ligne y-1
    signal lb2 : t_ligne := (others => (others => '0'));   -- ligne y-2
    attribute ram_style : string;
    attribute ram_style of lb1 : signal is "distributed";
    attribute ram_style of lb2 : signal is "distributed";

    signal r0, r1, r2 : STD_LOGIC_VECTOR(3*W-1 downto 0) := (others => '0');
    signal x       : natural range 0 to LARG_MAX := 0;
    signal y       : natural range 0 to 2047 := 0;
    signal x_r     : natural range 0 to LARG_MAX := 0;
    signal y_r     : natural range 0 to 2047 := 0;
    signal de_p    : STD_LOGIC := '0';
    signal de_r, hs_r, vs_r : STD_LOGIC := '0';

begin

    process (clk)
        variable adr  : natural range 0 to LARG_MAX-1;
        variable a, b : STD_LOGIC_VECTOR(W-1 downto 0);
    begin
        if rising_edge(clk) then
            -- memoires de ligne (lecture asynchrone puis ecriture)
            if x < LARG_MAX then adr := x; else adr := LARG_MAX - 1; end if;
            a := lb1(adr);
            b := lb2(adr);
            if de = '1' and x < LARG_MAX then
                lb1(adr) <= pix;
                lb2(adr) <= a;
            end if;

            if reset = '1' then
                r0 <= (others => '0'); r1 <= (others => '0'); r2 <= (others => '0');
                x <= 0; y <= 0; x_r <= 0; y_r <= 0;
                de_p <= '0'; de_r <= '0'; hs_r <= '0'; vs_r <= '0';
            else
                if de = '1' then
                    if x < LARG_MAX then
                        r0 <= r0(2*W-1 downto 0) & b;
                        r1 <= r1(2*W-1 downto 0) & a;
                        r2 <= r2(2*W-1 downto 0) & pix;
                        x  <= x + 1;
                    end if;
                else
                    x <= 0;
                end if;

                -- compteur de lignes : +1 a la fin de chaque ligne active
                if vs = VS_ACTIF then
                    y <= 0;
                elsif de_p = '1' and de = '0' and y < 2047 then
                    y <= y + 1;
                end if;
                de_p <= de;

                x_r  <= x;
                y_r  <= y;
                de_r <= de; hs_r <= hs; vs_r <= vs;
            end if;
        end if;
    end process;

    f0 <= r0; f1 <= r1; f2 <= r2;
    x_out <= x_r;
    y_out <= y_r;
    de_o <= de_r; hs_o <= hs_r; vs_o <= vs_r;

end architecture RTL;
