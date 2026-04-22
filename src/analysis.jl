using CSV, DataFrames, StatsPlots, Distributions, Dates
function teeprint(io1::IO, io2::IO, xs...)
    println(io1, xs...)
    println(io2, xs...)
end

# function to find entity ids of kithomes waited too long in machining
function filter_machine_times(df::DataFrame)
    counts = combine(groupby(df, [:evid, :khid, :ev_type]), nrow => :count)
    filtered = filter(:count => x -> x > 2, counts)

    return filtered[:, :khid]
end

function main()

    #Initialise the terminal logger
    ti=now()
    dstring=Dates.format(ti,"yyyy-mm-dd HH MM SS")
    fname=string("TerminalLog Time",dstring,".txt")
    fp = open(fname, "w")
    teeprint(fp, stdout, "Started at ", dstring, "\n")

    mkpath("qqplots")
    entities = CSV.read("../data/historical_kh_large.csv", DataFrame; comment="#")
    states = CSV.read("../data/historical_factory_large.csv", DataFrame; comment="#")

    interarrivals = diff(entities[:, :arr_time])

    
    # test using Q-Q plots for interarrival
    p1 = qqplot(Normal(mean(interarrivals), std(interarrivals)), interarrivals; title="Normal - Interarrival")
    p2 = qqplot(Exponential(mean(interarrivals)), interarrivals; title="Exponential")
    p3 = qqplot(Pareto(2.0, minimum(interarrivals)), interarrivals; title="Pareto")
    p4 = qqplot(Uniform(minimum(interarrivals), maximum(interarrivals)), interarrivals; title="Uniform")
    p = plot(p1,p2,p3,p4; layout=(2,2))
    savefig(p, "qqplots/Interarrival_QQPlots.png")
    teeprint(fp, stdout, "Displaying Q-Q plots for interarrival times. Press Enter to continue...\n")
    display(p)
    readline()

    # fitting Pareto distribution using method of matching moments

    interarrival_m1 = mean(interarrivals)
    interarrival_m2 = mean(interarrivals.^2)
    
    s2= interarrival_m2 - interarrival_m1^2 
    alpha = 1 + sqrt(interarrival_m2/s2) 
    ymin = (interarrival_m2/interarrival_m1) * (1-sqrt(s2/interarrival_m2)) 
    interarrival_plot=qqplot(Pareto(alpha,ymin), interarrivals; title=string("Pareto(,",round(alpha; digits=4),",",round(ymin; digits=4),")")) 
    savefig(interarrival_plot, "qqplots/Q-Q_plot_interarrival.png") 
    display(interarrival_plot) 
    readline()

    teeprint(fp, stdout, "Fitted distribution to interarrival times: Pareto(",alpha,",",ymin,")")

    machining_times = entities[:, :FCD_time] - entities[:, :start_machine]

    # test using Q-Q plots for machining times
    p1 = qqplot(Normal(mean(machining_times), std(machining_times)), machining_times; title="Normal - Machining")
    p2 = qqplot(Exponential(1/mean(machining_times)), machining_times; title="Exponential")
    p3 = qqplot(Pareto(2.0, minimum(machining_times)), machining_times; title="Pareto")
    p4 = qqplot(Uniform(minimum(machining_times), maximum(machining_times)), machining_times; title="Uniform")
    p_m= plot(p1,p2,p3,p4; layout=(2,2))
    savefig(p_m, "qqplots/Machining_QQPlots.png")
    teeprint(fp, stdout, "Displaying Q-Q plots for machining times. Press Enter to continue...\n")
    display(p_m)
    readline()

    filtered_ids = filter_machine_times(states)
    #remove filtered ids from entities
    filtered_entities = entities[.!in.(entities.entid, Ref(filtered_ids)), :]
    machining_times = filtered_entities[:, :FCD_time] - filtered_entities[:, :start_machine]

    # fitting Normal distribution using method of matching moments
    machining_m1 = mean(machining_times)
    machining_m2 = mean(machining_times.^2)
    
    sd= sqrt((machining_m2 - machining_m1^2 ))
    machining_plot=qqplot(Normal(machining_m1,sd ), interarrivals; title=string("Normal(,",round(machining_m1; digits=4),",",round(sd; digits=4),")")) 
    savefig(machining_plot, "qqplots/Q-Q_plot_machining_time.png") 
    display(machining_plot) 
    readline()

    teeprint(fp, stdout,"Fitted distribution to machining times: Normal(",machining_m1,",",sd,")")


    assembly_times = entities[:, :RfD_time] - entities[:, :start_assembly]

    # test using Q-Q plots for assembly times
    p1 = qqplot(Normal(mean(assembly_times), std(assembly_times)), assembly_times; title="Normal - Assembly")
    p2 = qqplot(Exponential(1/mean(assembly_times)), assembly_times; title="Exponential")
    p3 = qqplot(Pareto(2.0, minimum(assembly_times)), assembly_times; title="Pareto")
    p4 = qqplot(Uniform(minimum(assembly_times), maximum(assembly_times)), assembly_times; title="Uniform")
    p_a= plot(p1,p2,p3,p4; layout=(2,2))
    savefig(p_a, "qqplots/Assembly_QQPlots.png")
    teeprint(fp, stdout, "Displaying Q-Q plots for assembly times. Press Enter to continue...\n")
    display(p_a)
    readline()

    # fitting Exponential distribution using method of matching moments
    assembly_m1 = mean(assembly_times)
    assembly_plot=qqplot(Exponential(assembly_m1), assembly_times; title=string("Exponential(,",round(assembly_m1; digits=4),")"))
    savefig(assembly_plot, "qqplots/Q-Q_plot_assembly_time.png")
    display(assembly_plot)
    readline()

    teeprint(fp, stdout, "Fitted distribution to assembly times: Exponential(",assembly_m1,")")


    ti=now()
    dstring=Dates.format(ti,"yyyy-mm-dd HH MM SS")
    teeprint(fp, stdout, "Finished at ", dstring, "\n")
    # Close the terminal logger
    close(fp)


end

main()