-- ============================================================
-- TOP_NEXYS3 : demonstration des blocs TV_VGA sur Digilent Nexys 3
--
-- La Nexys 3 n'a pas d'entree video : la carte fabrique donc son
-- propre signal et les blocs travaillent dessus.
--
--   VGA_MIRE (640x480, 25 MHz) --+--> CONVERSION_NB --> port VGA
--        |                       |    (MATRICAGE inside)
--        +--> IMAGE_ROM ---------+    ^ SW0 = noir et blanc
--        |    (photo 256x240)    ^ SW3 = mire / photo
--        |                       |
--        |                       +--> MATRICAGE (Y) --> DETECT_CONTOURS --> port VGA
--        |                                                ^ SW4 = contours, SW5 = tout ou rien
--        |
--        +--> DETECT_SYNCHRO --> LED0..5, 7 seg
--        +--> PLL_NUM (XOR) --> LED6, Pmod JA
--        +--> composite synthetique --> DETECT_BURST --> LED7
--
-- Interrupteurs :
--   SW0 : '1' = image en noir et blanc
--   SW1 : reference de la PLL : '0' = hsync interne, '1' = JA10 (externe)
--   SW2 : '1' = burst present dans le composite synthetique
--   SW3 : '0' = mire de test, '1' = photo (256x240 doublee en 512x480,
--         centree ; SW0 la passe aussi en noir et blanc)
--   SW4 : '1' = contours de l'image affichee (mire ou photo), en niveaux de gris
--   SW5 : avec SW4, contours en tout ou rien (blanc sur noir)
--   SW6 : '1' = image inversee (negatif) ; en contours : traits noirs sur blanc
-- Boutons :
--   BTNS : reset general (compteur a zero, seuil a 128)
--   BTNU / BTND : seuil de contour + 8 / - 8
--   BTNR / BTNL : seuil de contour + 1 / - 1
--   (maintenu : le reglage defile tout seul ; seuil entre 0 et 255)
-- LEDs :
--   LED0 h_period_err, LED1 h_width_err, LED2 h_missing,
--   LED3 v_period_err, LED4 v_missing (allumees ~0.3 s par defaut)
--   LED5 sync_ok, LED6 PLL verrouillee, LED7 couleur (burst vu)
--   La synchro interne est parfaite : LED0..4 restent eteintes.
-- Afficheur 7 segments : SW4 = 1 : seuil de contour (decimal)
--                        sinon  : compteur cumule de defauts (hexa)
-- Pmod JA (oscilloscope) :
--   JA1 reference PLL, JA2 tick PLL, JA3 carre VCO, JA4 sortie XOR,
--   JA7 reference mise en forme (50 %) ; JA10 = entree hsync externe
--   (broches JA5/JA11 = GND, JA6/JA12 = 3.3 V)
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity TOP_NEXYS3 is
    generic (
        USE_DCM   : boolean  := true;       -- false : diviseur simple (simulation)
        N_STABLE  : positive := 250_000;    -- anti-rebond : 10 ms a 25 MHz
        LED_HOLD  : positive := 7_500_000;  -- duree d'allumage des LEDs de defaut (0.3 s)
        REP_DELAI : positive := 10_000_000; -- bouton maintenu : 1re repetition (0.4 s)
        REP_PER   : positive := 2_000_000;  -- puis une toutes les 0.08 s
        IMAGE     : string   := "../src/image_rom.txt"   -- contenu de la photo
    );
    port (
        clk      : in  STD_LOGIC;                       -- 100 MHz
        sw       : in  STD_LOGIC_VECTOR(7 downto 0);
        btns     : in  STD_LOGIC;                       -- reset
        btnu, btnd, btnl, btnr : in STD_LOGIC;          -- reglage du seuil
        led      : out STD_LOGIC_VECTOR(7 downto 0);
        seg      : out STD_LOGIC_VECTOR(6 downto 0);
        dp       : out STD_LOGIC;
        an       : out STD_LOGIC_VECTOR(3 downto 0);
        vgaRed   : out STD_LOGIC_VECTOR(2 downto 0);
        vgaGreen : out STD_LOGIC_VECTOR(2 downto 0);
        vgaBlue  : out STD_LOGIC_VECTOR(2 downto 1);
        Hsync    : out STD_LOGIC;
        Vsync    : out STD_LOGIC;
        JA_out   : out STD_LOGIC_VECTOR(4 downto 0);    -- JA1..JA4, JA7
        JA_in    : in  STD_LOGIC                        -- JA10
    );
end entity TOP_NEXYS3;

architecture Structurelle of TOP_NEXYS3 is

    -- ---------- primitive Xilinx (Spartan-6) ----------
    component DCM_SP is
        generic (
            CLKDV_DIVIDE   : real    := 2.0;
            CLKIN_PERIOD   : real    := 10.0;
            CLK_FEEDBACK   : string  := "1X"
        );
        port (
            CLKIN  : in  STD_LOGIC;
            CLKFB  : in  STD_LOGIC;
            RST    : in  STD_LOGIC;
            PSEN   : in  STD_LOGIC;
            PSINCDEC : in STD_LOGIC;
            PSCLK  : in  STD_LOGIC;
            DSSEN  : in  STD_LOGIC;
            CLK0   : out STD_LOGIC;
            CLKDV  : out STD_LOGIC;
            LOCKED : out STD_LOGIC
        );
    end component;

    component BUFG is
        port ( I : in STD_LOGIC; O : out STD_LOGIC );
    end component;

    -- ---------- blocs du projet ----------
    component VGA_MIRE is
        port (
            clk, reset : in STD_LOGIC;
            r, g, b    : out STD_LOGIC_VECTOR(7 downto 0);
            de, hs, vs : out STD_LOGIC;
            h_cnt, v_cnt : out STD_LOGIC_VECTOR(9 downto 0)
        );
    end component;

    component CONVERSION_NB is
        generic ( W : positive := 8 );
        port (
            clk, reset, nb_en  : in  STD_LOGIC;
            r_in, g_in, b_in   : in  STD_LOGIC_VECTOR(W-1 downto 0);
            de_in, hs_in, vs_in: in  STD_LOGIC;
            r_out, g_out, b_out: out STD_LOGIC_VECTOR(W-1 downto 0);
            de_out, hs_out, vs_out : out STD_LOGIC
        );
    end component;

    component DETECT_SYNCHRO is
        generic (
            H_PERIOD, H_WIDTH, V_LINES_MIN, V_LINES_MAX, OK_LINES : positive;
            H_TOL, H_WTOL, V_MISS_MARGIN : natural; ACTIVE_LOW : boolean
        );
        port (
            clk, reset, hsync, vsync : in STD_LOGIC;
            h_period_err, h_width_err, h_missing, v_period_err, v_missing, sync_ok : out STD_LOGIC;
            err_count : out STD_LOGIC_VECTOR(15 downto 0)
        );
    end component;

    component PLL_NUM is
        generic (
            CLK_HZ, REF_HZ, ACC_W : positive; KP_SHIFT, KI_SHIFT : natural;
            LOCK_TOL, LOCK_COUNT, MISS_MAX : positive
        );
        port (
            clk, reset, ref_in : in STD_LOGIC;
            pll_out, pll_tick : out STD_LOGIC;
            pll_phase : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);
            phase_err : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);
            locked, ref_sq, vco_out, xor_out : out STD_LOGIC
        );
    end component;

    component DETECT_BURST is
        generic (
            W : positive; WIN_START : natural; WIN_LEN : positive;
            AMP_MIN, DEADBAND : natural; MIN_REVERSALS, N_ON, N_OFF : positive;
            ACTIVE_LOW : boolean
        );
        port (
            clk, reset : in STD_LOGIC;
            video_in   : in STD_LOGIC_VECTOR(W-1 downto 0);
            hsync      : in STD_LOGIC;
            line_done, burst_line : out STD_LOGIC;
            burst_amp  : out STD_LOGIC_VECTOR(W-1 downto 0);
            color      : out STD_LOGIC
        );
    end component;

    component ANTI_REBOND is
        generic ( N_STABLE : positive );
        port ( clk, entree : in STD_LOGIC; sortie, appui : out STD_LOGIC );
    end component;

    component IMAGE_ROM is
        generic ( FICHIER : string );
        port (
            clk  : in  STD_LOGIC;
            addr : in  STD_LOGIC_VECTOR(15 downto 0);
            data : out STD_LOGIC_VECTOR(7 downto 0)
        );
    end component;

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

    component DETECT_CONTOURS is
        generic ( W, LARG_MAX : positive; VS_ACTIF : STD_LOGIC );
        port (
            clk, reset    : in  STD_LOGIC;
            y_in, seuil   : in  STD_LOGIC_VECTOR(W-1 downto 0);
            de, hs, vs    : in  STD_LOGIC;
            contour, bord : out STD_LOGIC_VECTOR(W-1 downto 0);
            de_o, hs_o, vs_o : out STD_LOGIC
        );
    end component;

    component REPETITION is
        generic ( DELAI, PERIODE : positive );
        port ( clk, niveau : in STD_LOGIC; impulsion : out STD_LOGIC );
    end component;

    component AFFICHEUR_7SEG is
        generic ( DIV_W : positive := 15 );
        port (
            clk    : in  STD_LOGIC;
            valeur : in  STD_LOGIC_VECTOR(15 downto 0);
            eteint : in  STD_LOGIC_VECTOR(3 downto 0);
            seg    : out STD_LOGIC_VECTOR(6 downto 0);
            dp     : out STD_LOGIC;
            an     : out STD_LOGIC_VECTOR(3 downto 0)
        );
    end component;

    -- ---------- horloge / reset ----------
    signal clk_pix, clk0_dcm, clk0_buf, clkdv_dcm, dcm_locked : STD_LOGIC;
    signal div_cnt   : unsigned(1 downto 0) := (others => '0');
    signal clk_div   : STD_LOGIC := '0';
    signal rst_sync  : STD_LOGIC_VECTOR(2 downto 0) := (others => '1');
    signal reset     : STD_LOGIC;

    -- ---------- commandes ----------
    signal sw_s      : STD_LOGIC_VECTOR(6 downto 0);
    signal btns_s    : STD_LOGIC;
    signal b_niv     : STD_LOGIC_VECTOR(3 downto 0);   -- U, D, R, L (anti-rebond)
    signal b_imp     : STD_LOGIC_VECTOR(3 downto 0);   -- avec repetition
    signal seuil     : unsigned(7 downto 0) := to_unsigned(128, 8);
    signal seuil_bcd : STD_LOGIC_VECTOR(15 downto 0);
    signal aff_val   : STD_LOGIC_VECTOR(15 downto 0);
    signal aff_off   : STD_LOGIC_VECTOR(3 downto 0);

    -- ---------- video ----------
    signal m_r, m_g, m_b : STD_LOGIC_VECTOR(7 downto 0);
    signal m_de, m_hs, m_vs : STD_LOGIC;
    signal h_cnt, v_cnt : STD_LOGIC_VECTOR(9 downto 0);
    signal img_addr  : STD_LOGIC_VECTOR(15 downto 0);
    signal img_data  : STD_LOGIC_VECTOR(7 downto 0);
    signal in_img    : STD_LOGIC := '0';
    signal s_r, s_g, s_b : STD_LOGIC_VECTOR(7 downto 0);   -- source choisie
    signal o_r, o_g, o_b : STD_LOGIC_VECTOR(7 downto 0);
    signal o_de, o_hs, o_vs : STD_LOGIC;

    -- ---------- contours ----------
    constant LAT_CONT : natural := 5;                 -- latence de DETECT_CONTOURS
    signal c_y       : STD_LOGIC_VECTOR(7 downto 0);
    signal c_de, c_hs, c_vs : STD_LOGIC;
    signal cont, bord : STD_LOGIC_VECTOR(7 downto 0);
    type t_pix is array (1 to LAT_CONT) of STD_LOGIC_VECTOR(26 downto 0);
    signal retard    : t_pix := (others => (others => '0'));   -- image normale retardee
    signal n_r, n_g, n_b : STD_LOGIC_VECTOR(7 downto 0);
    signal n_de, n_hs, n_vs : STD_LOGIC;
    signal f_r, f_g, f_b : STD_LOGIC_VECTOR(7 downto 0);       -- pixel final
    signal i_r, i_g, i_b : STD_LOGIC_VECTOR(7 downto 0);       -- apres inversion

    -- binaire 8 bits -> 3 chiffres decimaux (double dabble)
    function vers_bcd (v : unsigned(7 downto 0)) return STD_LOGIC_VECTOR is
        variable b : unsigned(11 downto 0) := (others => '0');
    begin
        for i in 7 downto 0 loop
            if b(3 downto 0)  > 4 then b(3 downto 0)  := b(3 downto 0)  + 3; end if;
            if b(7 downto 4)  > 4 then b(7 downto 4)  := b(7 downto 4)  + 3; end if;
            if b(11 downto 8) > 4 then b(11 downto 8) := b(11 downto 8) + 3; end if;
            b := b(10 downto 0) & v(i);
        end loop;
        return "0000" & std_logic_vector(b);
    end function;
    signal hs_mon, vs_mon : STD_LOGIC := '1';         -- synchros surveillees

    -- ---------- sorties des blocs ----------
    signal e_hp, e_hw, e_hm, e_vp, e_vm, s_ok : STD_LOGIC;
    signal err_count : STD_LOGIC_VECTOR(15 downto 0);
    signal pll_ref, pll_tick, pll_lock, pll_sq, pll_vco, pll_xor : STD_LOGIC;
    signal ext_sync  : STD_LOGIC_VECTOR(1 downto 0) := (others => '1');
    signal comp      : STD_LOGIC_VECTOR(7 downto 0) := x"40";
    signal color     : STD_LOGIC;

    -- ---------- LEDs ----------
    type t_hold is array (0 to 4) of natural range 0 to LED_HOLD;
    signal hold      : t_hold := (others => 0);
    signal err_vec   : STD_LOGIC_VECTOR(4 downto 0);

begin

    -- ========== horloge pixel 25 MHz ==========
    G_DCM : if USE_DCM generate
        U_DCM : DCM_SP
            generic map ( CLKDV_DIVIDE => 4.0, CLKIN_PERIOD => 10.0, CLK_FEEDBACK => "1X" )
            port map (
                CLKIN => clk, CLKFB => clk0_buf, RST => '0',
                PSEN => '0', PSINCDEC => '0', PSCLK => '0', DSSEN => '0',
                CLK0 => clk0_dcm, CLKDV => clkdv_dcm, LOCKED => dcm_locked
            );
        U_BUF0  : BUFG port map ( I => clk0_dcm,  O => clk0_buf );
        U_BUFDV : BUFG port map ( I => clkdv_dcm, O => clk_pix );
    end generate;

    G_DIV : if not USE_DCM generate
        process (clk)
        begin
            if rising_edge(clk) then
                div_cnt <= div_cnt + 1;
                clk_div <= div_cnt(1);
            end if;
        end process;
        clk_pix    <= clk_div;
        dcm_locked <= '1';
    end generate;

    -- reset synchrone : bouton central ou DCM pas encore verrouille
    process (clk_pix, dcm_locked)
    begin
        if dcm_locked = '0' then
            rst_sync <= (others => '1');
        elsif rising_edge(clk_pix) then
            rst_sync <= rst_sync(1 downto 0) & btns_s;
        end if;
    end process;
    reset <= rst_sync(2);

    -- ========== boutons et interrupteurs ==========
    U_SW0 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(0), sw_s(0), open );
    U_SW1 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(1), sw_s(1), open );
    U_SW2 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(2), sw_s(2), open );
    U_SW3 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(3), sw_s(3), open );
    U_SW4 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(4), sw_s(4), open );
    U_SW5 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(5), sw_s(5), open );
    U_SW6 : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, sw(6), sw_s(6), open );
    U_BU  : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, btnu, b_niv(3), open );
    U_BD  : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, btnd, b_niv(2), open );
    U_BR  : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, btnr, b_niv(1), open );
    U_BL  : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, btnl, b_niv(0), open );
    G_REP : for i in 0 to 3 generate
        U_REP : REPETITION generic map ( DELAI => REP_DELAI, PERIODE => REP_PER )
            port map ( clk => clk_pix, niveau => b_niv(i), impulsion => b_imp(i) );
    end generate;

    -- seuil de contour : +8 / -8 / +1 / -1, borne a 0..255
    process (clk_pix)
        variable s : integer range -8 to 263;
    begin
        if rising_edge(clk_pix) then
            if reset = '1' then
                seuil <= to_unsigned(128, 8);
            else
                s := to_integer(seuil);
                if b_imp(3) = '1' then s := s + 8; end if;
                if b_imp(2) = '1' then s := s - 8; end if;
                if b_imp(1) = '1' then s := s + 1; end if;
                if b_imp(0) = '1' then s := s - 1; end if;
                if s < 0 then s := 0; elsif s > 255 then s := 255; end if;
                seuil <= to_unsigned(s, 8);
            end if;
        end if;
    end process;
    U_BS  : ANTI_REBOND generic map ( N_STABLE ) port map ( clk_pix, btns,  btns_s, open );

    -- ========== mire VGA + conversion N/B -> port VGA ==========
    U_MIRE : VGA_MIRE
        port map (
            clk => clk_pix, reset => reset,
            r => m_r, g => m_g, b => m_b, de => m_de, hs => m_hs, vs => m_vs,
            h_cnt => h_cnt, v_cnt => v_cnt
        );

    -- ========== photo ==========
    -- Zone affichee : colonnes 64..575, lignes 0..479 (pixels doubles).
    -- Adresse = (v/2) * 256 + (h-64)/2, calculee depuis les compteurs :
    -- la ROM repond 1 clk plus tard, en meme temps que la mire.
    process (h_cnt, v_cnt)
        variable hx : unsigned(9 downto 0);
    begin
        hx := unsigned(h_cnt) - 64;
        img_addr <= v_cnt(8 downto 1) & std_logic_vector(hx(8 downto 1));
    end process;

    U_IMG : IMAGE_ROM
        generic map ( FICHIER => IMAGE )
        port map ( clk => clk_pix, addr => img_addr, data => img_data );

    process (clk_pix)
        variable h, v : natural range 0 to 1023;
    begin
        if rising_edge(clk_pix) then
            h := to_integer(unsigned(h_cnt));
            v := to_integer(unsigned(v_cnt));
            if h >= 64 and h < 576 and v < 480 then
                in_img <= '1';
            else
                in_img <= '0';
            end if;
        end if;
    end process;

    -- SW3 : mire ou photo. Les codes 3-3-2 sont etendus a 8 bits
    -- (bits recopies) pour passer dans le matricage / la conversion N/B.
    s_r <= m_r when sw_s(3) = '0' else
           img_data(7 downto 5) & img_data(7 downto 5) & img_data(7 downto 6)
               when in_img = '1' else (others => '0');
    s_g <= m_g when sw_s(3) = '0' else
           img_data(4 downto 2) & img_data(4 downto 2) & img_data(4 downto 3)
               when in_img = '1' else (others => '0');
    s_b <= m_b when sw_s(3) = '0' else
           img_data(1 downto 0) & img_data(1 downto 0) & img_data(1 downto 0) & img_data(1 downto 0)
               when in_img = '1' else (others => '0');

    U_NB : CONVERSION_NB
        generic map ( W => 8 )
        port map (
            clk => clk_pix, reset => reset, nb_en => sw_s(0),
            r_in => s_r, g_in => s_g, b_in => s_b,
            de_in => m_de, hs_in => m_hs, vs_in => m_vs,
            r_out => o_r, g_out => o_g, b_out => o_b,
            de_out => o_de, hs_out => o_hs, vs_out => o_vs
        );

    -- ========== contours ==========
    -- luminance de l'image choisie (meme latence que CONVERSION_NB)
    U_MATC : MATRICAGE
        generic map ( W => 8 )
        port map (
            clk => clk_pix, reset => reset,
            r_in => s_r, g_in => s_g, b_in => s_b,
            de_in => m_de, hs_in => m_hs, vs_in => m_vs,
            y_out => c_y, ry_out => open, by_out => open,
            de_out => c_de, hs_out => c_hs, vs_out => c_vs
        );

    U_CONT : DETECT_CONTOURS
        generic map ( W => 8, LARG_MAX => 640, VS_ACTIF => '0' )
        port map (
            clk => clk_pix, reset => reset, y_in => c_y,
            seuil => std_logic_vector(seuil),
            de => c_de, hs => c_hs, vs => c_vs,
            contour => cont, bord => bord,
            de_o => open, hs_o => open, vs_o => open
        );

    -- image normale retardee de LAT_CONT clk : les deux chemins ont la
    -- meme latence, l'ecran ne perd pas la synchro quand on bascule SW4
    process (clk_pix)
    begin
        if rising_edge(clk_pix) then
            retard(1) <= o_r & o_g & o_b & o_de & o_hs & o_vs;
            for i in 2 to LAT_CONT loop
                retard(i) <= retard(i-1);
            end loop;
        end if;
    end process;
    n_r  <= retard(LAT_CONT)(26 downto 19);
    n_g  <= retard(LAT_CONT)(18 downto 11);
    n_b  <= retard(LAT_CONT)(10 downto 3);
    n_de <= retard(LAT_CONT)(2);
    n_hs <= retard(LAT_CONT)(1);
    n_vs <= retard(LAT_CONT)(0);

    -- SW4 : contours (SW5 : tout ou rien), sinon image normale
    f_r <= n_r when sw_s(4) = '0' else bord when sw_s(5) = '1' else cont;
    f_g <= n_g when sw_s(4) = '0' else bord when sw_s(5) = '1' else cont;
    f_b <= n_b when sw_s(4) = '0' else bord when sw_s(5) = '1' else cont;

    -- SW6 : inversion (negatif)
    i_r <= not f_r when sw_s(6) = '1' else f_r;
    i_g <= not f_g when sw_s(6) = '1' else f_g;
    i_b <= not f_b when sw_s(6) = '1' else f_b;

    -- la Nexys 3 n'a que 3 bits R, 3 bits V, 2 bits B : on garde les poids forts
    vgaRed   <= i_r(7 downto 5) when n_de = '1' else (others => '0');
    vgaGreen <= i_g(7 downto 5) when n_de = '1' else (others => '0');
    vgaBlue  <= i_b(7 downto 6) when n_de = '1' else (others => '0');
    Hsync    <= n_hs;
    Vsync    <= n_vs;

    -- ========== synchros surveillees ==========
    -- copie registree des synchros de la mire (sert de reference de
    -- timing au composite synthetique du burst)
    process (clk_pix)
    begin
        if rising_edge(clk_pix) then
            if reset = '1' then
                hs_mon <= '1'; vs_mon <= '1';
            else
                hs_mon <= m_hs;
                vs_mon <= m_vs;
            end if;
        end if;
    end process;

    -- ========== detection de defauts de synchro ==========
    U_SYNC : DETECT_SYNCHRO
        generic map (
            H_PERIOD => 800, H_TOL => 8, H_WIDTH => 96, H_WTOL => 8,
            V_LINES_MIN => 525, V_LINES_MAX => 525, V_MISS_MARGIN => 8,
            OK_LINES => 8, ACTIVE_LOW => true
        )
        port map (
            clk => clk_pix, reset => reset, hsync => hs_mon, vsync => vs_mon,
            h_period_err => e_hp, h_width_err => e_hw, h_missing => e_hm,
            v_period_err => e_vp, v_missing => e_vm, sync_ok => s_ok,
            err_count => err_count
        );

    -- ========== PLL a XOR ==========
    process (clk_pix)
    begin
        if rising_edge(clk_pix) then
            ext_sync <= ext_sync(0) & JA_in;
        end if;
    end process;
    pll_ref <= not ext_sync(1) when sw_s(1) = '1' else not hs_mon;   -- actif haut

    U_PLL : PLL_NUM
        generic map (
            CLK_HZ => 25_000_000, REF_HZ => 31_250, ACC_W => 24,
            KP_SHIFT => 11, KI_SHIFT => 15,             -- P = 800 : a = 0.39, b = 0.024
            LOCK_TOL => 2**18, LOCK_COUNT => 16, MISS_MAX => 32
        )
        port map (
            clk => clk_pix, reset => reset, ref_in => pll_ref,
            pll_out => open, pll_tick => pll_tick, pll_phase => open, phase_err => open,
            locked => pll_lock, ref_sq => pll_sq, vco_out => pll_vco, xor_out => pll_xor
        );

    JA_out(0) <= pll_ref;
    JA_out(1) <= pll_tick;
    JA_out(2) <= pll_vco;
    JA_out(3) <= pll_xor;
    JA_out(4) <= pll_sq;

    -- ========== composite synthetique + detection du burst ==========
    -- synchro 16, palier 64, burst = sinus 25/6 MHz (+/-17) sur
    -- h = 760..791 (palier arriere, 104 clk apres le debut de hsync)
    process (clk_pix)
        variable h : natural range 0 to 1023;
    begin
        if rising_edge(clk_pix) then
            h := to_integer(unsigned(h_cnt));
            if hs_mon = '0' then
                comp <= x"10";
            elsif sw_s(2) = '1' and h >= 760 and h < 792 then
                case (h - 760) mod 6 is
                    when 0      => comp <= x"40";       -- 64
                    when 1 | 2  => comp <= x"51";       -- 64 + 17
                    when 3      => comp <= x"40";
                    when others => comp <= x"2F";       -- 64 - 17
                end case;
            else
                comp <= x"40";
            end if;
        end if;
    end process;

    U_BURST : DETECT_BURST
        generic map (
            W => 8, WIN_START => 100, WIN_LEN => 40, AMP_MIN => 16, DEADBAND => 2,
            MIN_REVERSALS => 8, N_ON => 4, N_OFF => 4, ACTIVE_LOW => true
        )
        port map (
            clk => clk_pix, reset => reset, video_in => comp, hsync => hs_mon,
            line_done => open, burst_line => open, burst_amp => open, color => color
        );

    -- ========== LEDs et afficheur ==========
    err_vec <= e_vm & e_vp & e_hm & e_hw & e_hp;

    -- une impulsion d'erreur (1 clk) allume la LED pendant LED_HOLD clk
    process (clk_pix)
    begin
        if rising_edge(clk_pix) then
            for i in 0 to 4 loop
                if err_vec(i) = '1' then
                    hold(i) <= LED_HOLD;
                elsif hold(i) > 0 then
                    hold(i) <= hold(i) - 1;
                end if;
            end loop;
        end if;
    end process;

    G_LED : for i in 0 to 4 generate
        led(i) <= '1' when hold(i) > 0 else '0';
    end generate;
    led(5) <= s_ok;
    led(6) <= pll_lock;
    led(7) <= color;

    -- afficheur : seuil en decimal (contours) ou compteur de defauts (hexa)
    seuil_bcd <= vers_bcd(seuil);
    aff_val <= seuil_bcd when sw_s(4) = '1' else err_count;
    -- en decimal, zeros non significatifs eteints (128, 64, 7)
    aff_off(3) <= sw_s(4);
    aff_off(2) <= '1' when sw_s(4) = '1' and seuil_bcd(11 downto 8) = "0000" else '0';
    aff_off(1) <= '1' when sw_s(4) = '1' and seuil_bcd(11 downto 4) = x"00" else '0';
    aff_off(0) <= '0';

    U_7SEG : AFFICHEUR_7SEG
        port map ( clk => clk_pix, valeur => aff_val, eteint => aff_off,
                   seg => seg, dp => dp, an => an );

end architecture Structurelle;
