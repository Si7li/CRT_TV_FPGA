-- ============================================================
-- FILTRE DE BOUCLE (equivalent numerique du filtre RC + pompe)
--
-- 1. Integration du XOR sur une periode du VCO :
--      s = s + 1 si xor = '1', s = s - 1 sinon
--    En fin de periode (update = tick du VCO) :
--      s = 2 x (temps haut) - periode = 4 x (dephasage - T/4)
--    donc l'erreur de phase, en LSB de l'accumulateur du VCO
--    (2^ACC_W = 1 periode), vaut  err = s x FTW0 / 4.
--    err > 0 : VCO en retard -> on accelere.
--
-- 2. Correcteur PI :
--      ftw = FTW0 + err / 2^KP_SHIFT + (somme des err) / 2^KI_SHIFT
--    L'integrateur garde KI_SHIFT bits fractionnaires (pas de
--    zone morte donc pas d'erreur statique). ftw est borne a
--    [FTW0/2, 2 FTW0] et l'integrateur est gele en butee
--    (anti-emballement).
--
-- Reglage : avec P = CLK_HZ / REF_HZ, a = P/2^KP_SHIFT et
-- b = P/2^KI_SHIFT, la boucle est stable et amortie pour
-- a ~ 0.3..0.6 et b ~ a/10 (defaut : a = 0.42, b = 0.026).
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity FILTRE_BOUCLE is
    generic (
        ACC_W    : positive := 24;          -- largeur de l'accumulateur du VCO
        FTW0     : positive := 9709;        -- mot de frequence nominal
        PERIOD   : positive := 1728;        -- periode nominale en clk
        KP_SHIFT : natural  := 12;
        KI_SHIFT : natural  := 16
    );
    port (
        clk       : in  STD_LOGIC;
        reset     : in  STD_LOGIC;
        xor_in    : in  STD_LOGIC;          -- sortie du comparateur
        update    : in  STD_LOGIC;          -- fin de periode du VCO
        ftw       : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);  -- commande du VCO
        phase_err : out STD_LOGIC_VECTOR(ACC_W-1 downto 0);  -- erreur mesuree (signe)
        err_valid : out STD_LOGIC           -- phase_err vient d'etre mise a jour
    );
end entity FILTRE_BOUCLE;

architecture RTL of FILTRE_BOUCLE is

    constant IW    : positive := ACC_W + 2;
    constant IIW   : positive := ACC_W + KI_SHIFT + 2;
    constant S_MAX : positive := 4 * PERIOD;        -- borne de l'integrale du XOR
    constant F_MIN : positive := FTW0 / 2;
    constant F_MAX : positive := 2 * FTW0;

    signal s       : integer range -S_MAX to S_MAX := 0;
    signal integ   : signed(IIW-1 downto 0) := (others => '0');
    signal ftw_r   : signed(IW-1 downto 0)  := to_signed(FTW0, IW);
    signal err_r   : signed(IW-1 downto 0)  := (others => '0');
    signal valid_r : STD_LOGIC := '0';

begin

    process (clk)
        variable pas     : integer range -1 to 1;
        variable err     : signed(IW-1 downto 0);
        variable integ_v : signed(IIW-1 downto 0);
        variable ftw_v   : signed(IW-1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                s       <= 0;
                integ   <= (others => '0');
                ftw_r   <= to_signed(FTW0, IW);
                err_r   <= (others => '0');
                valid_r <= '0';
            else
                if xor_in = '1' then pas := 1; else pas := -1; end if;
                valid_r <= '0';

                if update = '1' then
                    -- erreur de phase de la periode qui se termine
                    err := to_signed(s * FTW0 / 4, IW);
                    err_r   <= err;
                    valid_r <= '1';

                    -- correcteur PI
                    integ_v := integ + resize(err, IIW);
                    ftw_v   := to_signed(FTW0, IW)
                             + resize(shift_right(integ_v, KI_SHIFT), IW)
                             + shift_right(err, KP_SHIFT);
                    if ftw_v < F_MIN then
                        ftw_r <= to_signed(F_MIN, IW);
                    elsif ftw_v > F_MAX then
                        ftw_r <= to_signed(F_MAX, IW);
                    else
                        ftw_r <= ftw_v;
                        integ <= integ_v;           -- integrateur gele en butee
                    end if;

                    s <= pas;                       -- nouvelle periode
                elsif s + pas >= -S_MAX and s + pas <= S_MAX then
                    s <= s + pas;
                end if;
            end if;
        end if;
    end process;

    ftw       <= std_logic_vector(resize(ftw_r, ACC_W));
    phase_err <= std_logic_vector(resize(err_r, ACC_W));
    err_valid <= valid_r;

end architecture RTL;
