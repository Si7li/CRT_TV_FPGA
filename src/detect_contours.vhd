-- ============================================================
-- DETECTION DE CONTOURS (a partir de la luminance Y)
--
--   Y --> [FENETRE_3X3] --> flou 3x3 --> [FENETRE_3X3] --> Sobel --> contours
--
-- 1. Flou gaussien 3x3 :   1 2 1
--                          2 4 2   / 16
--                          1 2 1
--    Il efface le tramage de l'image (sinon chaque point de trame
--    serait vu comme un petit contour).
-- 2. Filtre de Sobel :
--      Gx = (droite) - (gauche)   avec poids 1 2 1
--      Gy = (bas)    - (haut)     avec poids 1 2 1
--      force du contour = |Gx| + |Gy|
-- Seuil (entree seuil, reglable en marche) :
--   contour : force du contour si elle depasse le seuil, sinon 0,
--             saturee a 2^W - 1 (niveaux de gris) ; seuil = 0 : tout
--   bord    : tout ou rien (blanc si force > seuil)
--
-- Latence : 5 clk, synchros retardees d'autant. Chaque fenetre
-- est centree un pixel et une ligne en arriere : l'image des
-- contours est decalee de 2 pixels vers la droite et 2 lignes
-- vers le bas. Les 4 premieres colonnes et lignes valent 0.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity DETECT_CONTOURS is
    generic (
        W        : positive := 8;
        LARG_MAX : positive := 640;
        VS_ACTIF : STD_LOGIC := '0'
    );
    port (
        clk     : in  STD_LOGIC;
        reset   : in  STD_LOGIC;
        y_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);   -- luminance
        seuil   : in  STD_LOGIC_VECTOR(W-1 downto 0);   -- seuil de contour
        de, hs, vs : in STD_LOGIC;
        contour : out STD_LOGIC_VECTOR(W-1 downto 0);
        bord    : out STD_LOGIC_VECTOR(W-1 downto 0);
        de_o, hs_o, vs_o : out STD_LOGIC
    );
end entity DETECT_CONTOURS;

architecture RTL of DETECT_CONTOURS is

    component FENETRE_3X3 is
        generic ( W, LARG_MAX : positive; VS_ACTIF : STD_LOGIC );
        port (
            clk, reset : in  STD_LOGIC;
            pix        : in  STD_LOGIC_VECTOR(W-1 downto 0);
            de, hs, vs : in  STD_LOGIC;
            f0, f1, f2 : out STD_LOGIC_VECTOR(3*W-1 downto 0);
            x_out      : out natural range 0 to LARG_MAX;
            y_out      : out natural range 0 to 2047;
            de_o, hs_o, vs_o : out STD_LOGIC
        );
    end component;

    constant VMAX : natural := 2**W - 1;

    -- pixel k (0 = colonne x-2, 2 = colonne x) d'une ligne de fenetre
    function px (f : STD_LOGIC_VECTOR; k : natural) return integer is
        variable v : STD_LOGIC_VECTOR(f'length-1 downto 0) := f;
        constant L : natural := f'length / 3;
    begin
        return to_integer(unsigned(v((3-k)*L-1 downto (2-k)*L)));
    end function;

    -- etage 1 : fenetre sur Y
    signal a0, a1, a2 : STD_LOGIC_VECTOR(3*W-1 downto 0);
    signal a_de, a_hs, a_vs : STD_LOGIC;

    -- etage 2 : flou
    signal flou : STD_LOGIC_VECTOR(W-1 downto 0) := (others => '0');
    signal b_de, b_hs, b_vs : STD_LOGIC := '0';

    -- etage 3 : fenetre sur l'image floue
    signal c0, c1, c2 : STD_LOGIC_VECTOR(3*W-1 downto 0);
    signal c_x : natural range 0 to LARG_MAX;
    signal c_y : natural range 0 to 2047;
    signal c_de, c_hs, c_vs : STD_LOGIC;

    -- etage 4 : gradients
    signal gx, gy  : integer range -4*VMAX to 4*VMAX := 0;
    signal d_ok    : boolean := false;
    signal d_de, d_hs, d_vs : STD_LOGIC := '0';

    -- etage 5 : force du contour
    signal cont_r, bord_r : STD_LOGIC_VECTOR(W-1 downto 0) := (others => '0');
    signal e_de, e_hs, e_vs : STD_LOGIC := '0';

begin

    U_F1 : FENETRE_3X3
        generic map ( W => W, LARG_MAX => LARG_MAX, VS_ACTIF => VS_ACTIF )
        port map (
            clk => clk, reset => reset, pix => y_in, de => de, hs => hs, vs => vs,
            f0 => a0, f1 => a1, f2 => a2, x_out => open, y_out => open,
            de_o => a_de, hs_o => a_hs, vs_o => a_vs
        );

    -- flou gaussien 3x3
    process (clk)
        variable s : integer range 0 to 16 * VMAX;
    begin
        if rising_edge(clk) then
            s :=     px(a0,0) + 2*px(a0,1) +   px(a0,2)
                 + 2*px(a1,0) + 4*px(a1,1) + 2*px(a1,2)
                 +   px(a2,0) + 2*px(a2,1) +   px(a2,2);
            flou <= std_logic_vector(to_unsigned(s / 16, W));
            b_de <= a_de; b_hs <= a_hs; b_vs <= a_vs;
        end if;
    end process;

    U_F2 : FENETRE_3X3
        generic map ( W => W, LARG_MAX => LARG_MAX, VS_ACTIF => VS_ACTIF )
        port map (
            clk => clk, reset => reset, pix => flou, de => b_de, hs => b_hs, vs => b_vs,
            f0 => c0, f1 => c1, f2 => c2, x_out => c_x, y_out => c_y,
            de_o => c_de, hs_o => c_hs, vs_o => c_vs
        );

    -- Sobel : gradients horizontal et vertical
    process (clk)
    begin
        if rising_edge(clk) then
            gx <= (px(c0,2) + 2*px(c1,2) + px(c2,2)) - (px(c0,0) + 2*px(c1,0) + px(c2,0));
            gy <= (px(c2,0) + 2*px(c2,1) + px(c2,2)) - (px(c0,0) + 2*px(c0,1) + px(c0,2));
            -- les 2 fenetres doivent etre entierement dans l'image
            d_ok <= c_x >= 4 and c_y >= 4;
            d_de <= c_de; d_hs <= c_hs; d_vs <= c_vs;
        end if;
    end process;

    -- force du contour, saturation, seuil
    process (clk)
        variable m : integer range 0 to 8 * VMAX;
        variable s : integer range 0 to VMAX;
    begin
        if rising_edge(clk) then
            m := abs(gx) + abs(gy);
            s := to_integer(unsigned(seuil));
            if not d_ok or d_de = '0' or m <= s then
                cont_r <= (others => '0');
                bord_r <= (others => '0');
            else
                if m > VMAX then
                    cont_r <= (others => '1');
                else
                    cont_r <= std_logic_vector(to_unsigned(m, W));
                end if;
                bord_r <= (others => '1');                  -- m > seuil
            end if;
            e_de <= d_de; e_hs <= d_hs; e_vs <= d_vs;
        end if;
    end process;

    contour <= cont_r;
    bord    <= bord_r;
    de_o <= e_de; hs_o <= e_hs; vs_o <= e_vs;

end architecture RTL;
