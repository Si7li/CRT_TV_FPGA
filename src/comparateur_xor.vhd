-- ============================================================
-- COMPARATEUR DE PHASE A XOR
--
-- Un XOR ne mesure bien la phase qu'entre deux signaux carres
-- de rapport cyclique 50 %. La synchro ligne est une impulsion
-- courte (4.7 us sur 64 us), on la met donc en forme d'abord :
--
--   ref_in  _|^|_____________|^|_____________   (hsync)
--   ref_sq  _|^^^^^^^|_______|^^^^^^^|_______   (50 %, monostable P0/2)
--   vco_in  _____|^^^^^^^|_______|^^^^^^^|___   (carre du VCO)
--   xor_out _|^^^|___|^^^|___|^^^|___|^^^|___
--
-- Rapport cyclique du XOR = 2 x dephasage / periode.
-- Verrouille : XOR a 50 %, soit vco_in en quadrature (T/4).
-- Si la synchro manque, ref_sq reste a 0 : le XOR recopie
-- vco_in (50 %) et ne donne donc aucune fausse correction.
--
-- Latence du chemin ref : 3 clk (2 bascules de resynchro + 1).
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity COMPARATEUR_XOR is
    generic (
        HALF_PERIOD : positive := 864       -- P0/2 en clk (27 MHz / 15625 / 2)
    );
    port (
        clk      : in  STD_LOGIC;
        reset    : in  STD_LOGIC;
        ref_in   : in  STD_LOGIC;           -- synchro de reference (actif haut)
        vco_in   : in  STD_LOGIC;           -- carre 50 % issu du VCO
        ref_sq   : out STD_LOGIC;           -- reference mise en forme 50 %
        ref_edge : out STD_LOGIC;           -- impulsion 1 clk a chaque synchro
        xor_out  : out STD_LOGIC            -- sortie du comparateur
    );
end entity COMPARATEUR_XOR;

architecture RTL of COMPARATEUR_XOR is

    signal ref_d  : STD_LOGIC_VECTOR(2 downto 0) := (others => '0');
    signal cnt    : natural range 0 to HALF_PERIOD := 0;
    signal sq     : STD_LOGIC := '0';
    signal edge_r : STD_LOGIC := '0';
    signal xor_r  : STD_LOGIC := '0';

begin

    process (clk)
        variable edge : boolean;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                ref_d  <= (others => '0');
                cnt    <= 0;
                sq     <= '0';
                edge_r <= '0';
                xor_r  <= '0';
            else
                -- resynchronisation + detection du front montant
                ref_d <= ref_d(1 downto 0) & ref_in;
                edge  := ref_d(2) = '0' and ref_d(1) = '1';

                -- monostable : ref_sq = '1' pendant HALF_PERIOD clk
                if edge then
                    cnt <= HALF_PERIOD - 1;
                    sq  <= '1';
                elsif cnt > 0 then
                    cnt <= cnt - 1;
                else
                    sq  <= '0';
                end if;

                if edge then edge_r <= '1'; else edge_r <= '0'; end if;

                -- le comparateur de phase
                xor_r <= sq xor vco_in;
            end if;
        end if;
    end process;

    ref_sq   <= sq;
    ref_edge <= edge_r;
    xor_out  <= xor_r;

end architecture RTL;
