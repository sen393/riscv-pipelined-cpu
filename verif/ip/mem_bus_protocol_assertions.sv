module mem_bus_protocol_assertions (
    mem_bus_if bus
);

    // --------------------------------------------------------
    // Outstanding transaction tracking
    // --------------------------------------------------------

    logic pending_q;

    logic req_fire;
    logic rsp_fire;

    assign req_fire = bus.req_valid && bus.req_ready;
    assign rsp_fire = bus.rsp_valid && bus.rsp_ready;

    always_ff @(posedge bus.clk) begin

        if (bus.rst)
            pending_q <= 1'b0;

        else if (req_fire)
            pending_q <= 1'b1;

        else if (rsp_fire)
            pending_q <= 1'b0;

    end

    // --------------------------------------------------------
    // Request stability
    // --------------------------------------------------------

    a_req_stable: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        (bus.req_valid && !bus.req_ready)
        |=>
        (
            bus.req_valid &&
            $stable({
                bus.req_addr,
                bus.req_write,
                bus.req_wdata,
                bus.req_wstrb
            })
        )

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Request changed while stalled");

    // --------------------------------------------------------
    // Response stability
    // --------------------------------------------------------

    a_rsp_stable: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        (bus.rsp_valid && !bus.rsp_ready)
        |=>
        (
            bus.rsp_valid &&
            $stable({
                bus.rsp_rdata,
                bus.rsp_err
            })
        )

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Response changed while stalled");

    // --------------------------------------------------------
    // Single outstanding transaction
    // --------------------------------------------------------

    a_single_outstanding: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        req_fire |-> !pending_q

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Multiple outstanding requests");

    // --------------------------------------------------------
    // Response requires pending request
    // --------------------------------------------------------

    a_rsp_pending: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        bus.rsp_valid |-> pending_q

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Response without pending request");

    // --------------------------------------------------------
    // Reset behavior
    // --------------------------------------------------------

    a_reset_idle: assert property (
        @(posedge bus.clk)

        bus.rst |->
        (!bus.req_ready && !bus.rsp_valid)

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Slave interface active during reset");

    // --------------------------------------------------------
    // Known handshake signals
    // --------------------------------------------------------

    a_known_controls: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        !$isunknown({
            bus.req_valid,
            bus.req_ready,
            bus.rsp_valid,
            bus.rsp_ready
        })

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Unknown handshake signal");

    // --------------------------------------------------------
    // Known request fields
    // --------------------------------------------------------

    a_known_request: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        bus.req_valid |->
        !$isunknown({
            bus.req_addr,
            bus.req_write
        })

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Unknown request control fields");

    a_known_write_data: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        (bus.req_valid && bus.req_write) |->
        !$isunknown({
            bus.req_wdata,
            bus.req_wstrb
        })

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Unknown write payload");

    // --------------------------------------------------------
    // Known response error indicator
    // --------------------------------------------------------

    a_known_rsp_error: assert property (
        @(posedge bus.clk)
        disable iff (bus.rst !== 1'b0)

        bus.rsp_valid |->
        !$isunknown(bus.rsp_err)

    ) else $fatal(1,
        "[BUS_ASSERT] %m: Unknown response error indicator");

endmodule

