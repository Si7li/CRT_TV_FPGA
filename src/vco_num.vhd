-- ============================================================
-- VCO NUMERIQUE (oscillateur commande, type NCO)
--
-- Accumulateur de phase ACC_W bits, incremente de ftw a chaque
-- coup d'horloge :  f_vco = ftw x CLK_HZ / 2^ACC_W
--
--   vco_sq   : bit de poids fort = carre 50 % a f_vco
--              (va au comparateur XOR)
--   phase    : position dans la periode, 0 = debut de ligne
--   tick     : impulsion 1 clk quand phase repasse par 0
--   osc_out  : carre 50 % recale (haut pendant la 1re moitie de ligne) :
--              EN PHASE avec la reference une fois verrouille
--
-- Le XOR verrouille le carre en quadrature : le bit de poids
-- fort monte T/4 apres la synchro. A l'instant de la synchro
-- l'accumulateur vaut donc 1/4 de tour (moins la latence du
-- comparateur), d'ou le decalage PHASE_OFS retire ici pour que
-- tick tombe sur la synchro.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity VCO_NUM is
    generic (
        ACC_W     : positive := 24;
        PHASE_OFS : natural  := 2**22       -- 1/4 de tour par defaut
    );
    port (
        clk    : in  STD_LOGIC;
        reset  : in  STD_LOGIC;
        ftw    : in  STD_LOGIC_VECTOR(ACC_W-1 downto 0);   -- commande
        vco_sq : out STD_LOGIC;
        phase  : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);
        tick   : out STD_LOGIC;
        osc_out: out STD_LOGIC
    );
end entity VCO_NUM;

architecture RTL of VCO_NUM is

    constant OFS : unsigned(ACC_W-1 downto 0) := to_unsigned(PHASE_OFS, ACC_W);

    signal acc    : unsigned(ACC_W-1 downto 0) := (others => '0');
    signal tick_r : STD_LOGIC := '0';
    signal osc_r  : STD_LOGIC := '0';

begin

    process (clk)
        variable acc_n, ph, ph_n : unsigned(ACC_W-1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                acc    <= (others => '0');
                tick_r <= '0';
                osc_r  <= '0';
            else
                acc_n := acc + unsigned(ftw);
                ph    := acc - OFS;
                ph_n  := acc_n - OFS;
                -- la phase passe de la 2e moitie a la 1re : debordement
                tick_r <= ph(ACC_W-1) and not ph_n(ACC_W-1);
                osc_r  <= not ph_n(ACC_W-1);       -- 1re moitie de la periode
                acc    <= acc_n;
            end if;
        end if;
    end process;

    vco_sq <= acc(ACC_W-1);
    phase  <= std_logic_vector(acc - OFS);
    tick   <= tick_r;
    osc_out <= osc_r;

end architecture RTL;
