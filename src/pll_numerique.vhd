-- ============================================================
-- PLL NUMERIQUE A XOR ET VCO, verrouillee sur la synchro ligne
--
--            +----------------+    +---------------+    +---------+
--  ref_in -->| COMPARATEUR    |--->| FILTRE_BOUCLE |--->| VCO_NUM |--+--> pll_tick
--            | XOR            |xor |  (integr.+PI) |ftw |         |  |    pll_phase
--            +----------------+    +---------------+    +---------+  |
--                    ^                     ^ update (tick)    |      |
--                    +------------ vco_sq -+------------------+------+
--
-- Volant : si la synchro manque, le XOR reste a 50 % (erreur
-- nulle) et le VCO continue a la derniere frequence.
--
-- Verrou : locked = '1' apres LOCK_COUNT periodes consecutives
-- avec synchro presente et |erreur| < LOCK_TOL. Retombe si
-- l'erreur depasse LOCK_TOL ou si la synchro manque pendant
-- MISS_MAX periodes.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity PLL_NUM is
    generic (
        CLK_HZ     : positive := 27_000_000;
        REF_HZ     : positive := 15_625;    -- frequence ligne PAL
        ACC_W      : positive := 24;        -- largeur du VCO (<= 28)
        KP_SHIFT   : natural  := 12;
        KI_SHIFT   : natural  := 16;
        LOCK_TOL   : positive := 2**18;     -- en LSB de phase (2^24 = 1 periode)
        LOCK_COUNT : positive := 16;
        MISS_MAX   : positive := 32
    );
    port (
        clk       : in  STD_LOGIC;
        reset     : in  STD_LOGIC;
        ref_in    : in  STD_LOGIC;          -- synchro de reference (actif haut)
        pll_out   : out STD_LOGIC;          -- SORTIE : carre 50 %, en phase avec l'entree
        pll_tick  : out STD_LOGIC;          -- impulsion 1 clk par periode
        pll_phase : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);  -- position dans la ligne
        phase_err : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);  -- derniere erreur (signe)
        locked    : out STD_LOGIC;
        -- signaux internes, utiles pour les chronogrammes
        ref_sq    : out STD_LOGIC;
        vco_out   : out STD_LOGIC;
        xor_out   : out STD_LOGIC
    );
end entity PLL_NUM;

architecture Structurelle of PLL_NUM is

    constant PERIOD : positive := CLK_HZ / REF_HZ;
    -- mot de frequence nominal : REF_HZ * 2^ACC_W / CLK_HZ
    constant FTW0   : positive :=
        integer(real(REF_HZ) * (2.0 ** ACC_W) / real(CLK_HZ));
    -- 1/4 de tour (quadrature du XOR) moins la latence du chemin ref
    constant LAT_REF   : natural := 3;
    constant PHASE_OFS : natural := 2**(ACC_W-2) - LAT_REF * FTW0;

    component COMPARATEUR_XOR is
        generic ( HALF_PERIOD : positive );
        port (
            clk, reset, ref_in, vco_in : in  STD_LOGIC;
            ref_sq, ref_edge, xor_out  : out STD_LOGIC
        );
    end component;

    component FILTRE_BOUCLE is
        generic ( ACC_W, FTW0, PERIOD : positive; KP_SHIFT, KI_SHIFT : natural );
        port (
            clk, reset, xor_in, update : in  STD_LOGIC;
            ftw, phase_err             : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);
            err_valid                  : out STD_LOGIC
        );
    end component;

    component VCO_NUM is
        generic ( ACC_W : positive; PHASE_OFS : natural );
        port (
            clk, reset : in  STD_LOGIC;
            ftw        : in  STD_LOGIC_VECTOR(ACC_W-1 downto 0);
            vco_sq     : out STD_LOGIC;
            phase      : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);
            tick       : out STD_LOGIC;
            osc_out    : out STD_LOGIC
        );
    end component;

    signal s_xor, s_vco, s_tick, s_edge, s_sq, s_valid : STD_LOGIC;
    signal s_ftw, s_err : STD_LOGIC_VECTOR(ACC_W-1 downto 0);

    signal ref_seen : STD_LOGIC := '0';
    signal lock_cnt : natural range 0 to LOCK_COUNT := 0;
    signal miss_cnt : natural range 0 to MISS_MAX := 0;
    signal lock_r   : STD_LOGIC := '0';

begin

    U_PD : COMPARATEUR_XOR
        generic map ( HALF_PERIOD => PERIOD / 2 )
        port map (
            clk => clk, reset => reset, ref_in => ref_in, vco_in => s_vco,
            ref_sq => s_sq, ref_edge => s_edge, xor_out => s_xor
        );

    U_FILTRE : FILTRE_BOUCLE
        generic map ( ACC_W => ACC_W, FTW0 => FTW0, PERIOD => PERIOD,
                      KP_SHIFT => KP_SHIFT, KI_SHIFT => KI_SHIFT )
        port map (
            clk => clk, reset => reset, xor_in => s_xor, update => s_tick,
            ftw => s_ftw, phase_err => s_err, err_valid => s_valid
        );

    U_VCO : VCO_NUM
        generic map ( ACC_W => ACC_W, PHASE_OFS => PHASE_OFS )
        port map (
            clk => clk, reset => reset, ftw => s_ftw,
            vco_sq => s_vco, phase => pll_phase, tick => s_tick, osc_out => pll_out
        );

    -- detecteur de verrouillage (une decision par periode du VCO)
    process (clk)
        variable seen : boolean;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                ref_seen <= '0';
                lock_cnt <= 0;
                miss_cnt <= 0;
                lock_r   <= '0';
            else
                if s_edge = '1' then
                    ref_seen <= '1';
                end if;

                if s_valid = '1' then
                    seen := ref_seen = '1' or s_edge = '1';
                    ref_seen <= '0';
                    if seen then
                        miss_cnt <= 0;
                        if abs(signed(s_err)) < LOCK_TOL then
                            if lock_cnt < LOCK_COUNT then
                                lock_cnt <= lock_cnt + 1;
                            else
                                lock_r <= '1';
                            end if;
                        else
                            lock_cnt <= 0;
                            lock_r   <= '0';
                        end if;
                    elsif miss_cnt < MISS_MAX then
                        miss_cnt <= miss_cnt + 1;
                    else
                        lock_cnt <= 0;
                        lock_r   <= '0';
                    end if;
                end if;
            end if;
        end if;
    end process;

    pll_tick  <= s_tick;
    phase_err <= s_err;
    locked    <= lock_r;
    ref_sq    <= s_sq;
    vco_out   <= s_vco;
    xor_out   <= s_xor;

end architecture Structurelle;
