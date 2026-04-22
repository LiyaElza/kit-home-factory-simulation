using CSV
using DataFrames
using DataStructures
using Dates
using StableRNGs
using Distributions
using StatsPlots

include("factory_fns.jl")
include("factory_output.jl")

function teeprint(io1::IO, io2::IO, xs...)
    println(io1, xs...)
    println(io2, xs...)
end

#the function for running simulations
function harness(fp,factory_parameters, max_T, n_servers, time_units, seeds)
    
    no_prints = 20
    # "Simulation harness" - loop over seeds and parameters values
    for seed in seeds
        for k in 1:nrow(factory_parameters)

            # printing scenario 0 once every 20 seeds to see the progress
            if seed%no_prints == 0 && k == 1
                teeprint(fp, stdout,"Running seed ",seed,", scenario ",k-1, ) 
            end
            # Parameter values
            factory_space = factory_parameters[k,:factory_space]
            ia_time = [factory_parameters[k,:ia_time_alpha], factory_parameters[k,:ia_time_ymin]]
            machine_time = [factory_parameters[k,:machine_time_mean], factory_parameters[k,:machine_time_variance]]
            assembly_time = [factory_parameters[k,:assembly_time]]
            P = Parameters(n_servers,seed,max_T,ia_time,machine_time,assembly_time,factory_space,time_units)


             # file directory and name
            dir = string("./data/seed",string(P.seed)) # define the directory name
            mkpath(dir) # this creates the directory
            file_kh = string(dir,"/kh",k-1,"_","maxT",string(max_T),"_space",factory_space,".csv")  # the name of the entities data file
            file_factory = string(dir,"/factory",k-1,"_","maxT",string(max_T),"_space",factory_space,".csv")          # the name of the state data file
            fref_kh = open(file_kh, "w") # open the file for writing
            fref_factory = open(file_factory, "w")          # open the file for writing

            write_metadata(fref_kh)
            write_metadata(fref_factory)
            write_parameters(fref_kh, P)
            write_parameters(fref_factory, P)

            # headers
            println(
                fref_kh,
                "entid,arr_time,start_machine,FCD_time,start_assembly,RfD_time",
            )
            println(
                fref_factory,
                "time,evid,ev_type,khid,B/A,num_queue1,num_queue2,machine,assembly",
            )

            # run the actual simulation
            (factory, Rfns) = initialise(P)
            run!(factory, P, Rfns, fref_factory, fref_kh)


            # close the files
            close(fref_kh)
            close(fref_factory)



        end
    end

end

# calculate ensemble average for a given scenario
function calculate_averages(fp,params, seeds, max_T, scenario)
    scenario_flowthrough = 0.0
    scenario_average_machining_waiting = 0.0
    scenario_average_assembly_waiting = 0.0 
    scenario_weighted_queue_shed = 0.0
    for seed in seeds
            dir = string("./data/seed",string(seed)) # define the directory name
            factory_space = params[scenario+1,:factory_space]
            factory_file = string(dir,"/factory",scenario,"_","maxT",string(max_T),"_space",factory_space,".csv") # the name of the state data file
            state = CSV.read(factory_file, DataFrame; comment="#")
            kh_file = string(dir,"/kh",scenario,"_","maxT",string(max_T),"_space",factory_space,".csv")  # the name of the entities data file
            entities = CSV.read(kh_file, DataFrame; comment="#")

            #convert hours to days and find average daily flowthrough
            flowthrough_days = round.(Int64, (entities.RfD_time./24.0))
            unique_day_vals = unique(flowthrough_days)

            day_counts = zeros(length(unique_day_vals))
            for i in 1:length(unique_day_vals)
                day_counts[i] = sum(flowthrough_days .== unique_day_vals[i])
            end
            avg_flowthrough = mean(day_counts)
    
            #find average waiting times for machining and assembly
            machining_waiting = (entities.start_machine - entities.arr_time)
            average_machining_waiting = mean(machining_waiting)

            assembly_waiting = (entities.start_assembly - entities.FCD_time)
            average_assembly_waiting = mean(assembly_waiting)

            #weighted average queue in the shed for assembly
            time_diffs = diff(state.time)
            time_weighted_average = 0.0
            for i in 1:length(time_diffs)
                time_weighted_average += time_diffs[i] * state.num_queue2[i]
            end
            weighted_queue_shed = time_weighted_average / sum(time_diffs)

            # accumulate average obver seeds
            scenario_flowthrough += avg_flowthrough
            scenario_average_machining_waiting += average_machining_waiting
            scenario_average_assembly_waiting += average_assembly_waiting
            scenario_weighted_queue_shed+= weighted_queue_shed

    end

    #printing average of each scenario
    teeprint(fp, stdout,"Scenario ",scenario,":")
    teeprint(fp, stdout," Average Daily Flowthrough: ",scenario_flowthrough/length(seeds))
    teeprint(fp, stdout," Average Machining Waiting Time: ",scenario_average_machining_waiting/length(seeds))
    teeprint(fp, stdout," Average Assembly Waiting Time: ",scenario_average_assembly_waiting/length(seeds))
    teeprint(fp, stdout," Weighted Average Queue in Shed for Assembly: ",scenario_weighted_queue_shed/length(seeds))
    
end

# calculate ensembled average for all 4 scenarios
function ensembled_averages(fp,parameters, seeds, max_T)
    for scenario in 1:4
        calculate_averages(fp,parameters,seeds, max_T,scenario-1)
    end
    
end

# function to create time windows based on time and window length
function create_windows(final_time::Float64, window_length::Float64)
    j=0
    num_windows = ceil(final_time/window_length)
    num_windows = convert(Int64,num_windows)

    windows = zeros(num_windows,2)
    window_avs = DataFrame(midpoints = zeros(num_windows), machine_queue_length = zeros(num_windows), assembly_queue_length = zeros(num_windows))
    while j*window_length < final_time
        left_edge = j*window_length
        right_edge = (j+1)*window_length
        midpoint = (left_edge+right_edge)/2
        j=j+1
        windows[j,1]=left_edge
        windows[j,2]=right_edge
        window_avs[j,:midpoints]=midpoint
    end
    return windows, window_avs
end

# function to calculate windowed averages for each scenario
function calc_window_av(seeds,windows,window_avs,scenario,max_T, factory_space)
    num_windows = size(windows,1)
    for j = 1:num_windows #Loop over windows
        leftj = windows[j,1]
        rightj = windows[j,2]
        
        window_machine_av =0
        window_assembly_av =0
        for k = 1:length(seeds) #Loop over seeds
            sk=seeds[k]
            
            state_file = string("data/seed",sk,"/factory",scenario,"_","maxT",string(max_T),"_space",factory_space,".csv")
            state = CSV.read(state_file, DataFrame; comment = "#")
            
            staterow = 1
            window_time =state[staterow,:time]
            max_file_time = state[end,:time]
            
            window_machine =0
            window_assembly =0
            window_rows =0
            while (window_time < rightj) && (window_time < max_file_time)
                
                window_time = state[staterow,:time]
                
                if leftj <= window_time
                    waiting_machine = state[:,:num_queue1][staterow]
                    waiting_assembly = state[:,:num_queue2][staterow]
                    window_machine = window_machine + waiting_machine
                    window_assembly = window_assembly + waiting_assembly
                    window_rows = window_rows + 1
                    
                end
                staterow=staterow+1
            end
            window_wait_machine = window_machine/(window_rows)
            window_wait_assembly = window_assembly/(window_rows)
            
            window_machine_av = window_machine_av + window_wait_machine
            window_assembly_av = window_assembly_av + window_wait_assembly
        end
        window_machine_av /= length(seeds)
        window_assembly_av /= length(seeds)
        window_avs[j,:machine_queue_length]=window_machine_av
        window_avs[j,:assembly_queue_length]=window_assembly_av
    end
    return window_avs    
end

# calculate windowed average for all 4 scenarios and plotting it over time
function windowed_averages(fp,parameters, seeds, final_time)
    window_length = 50.0
    
    windows, window_avs = create_windows(final_time,window_length)
    
    for scenario in 1:4
        params = parameters[scenario,:]
        window_avs = calc_window_av(seeds,windows,window_avs,scenario-1, final_time, params.factory_space)
        machining_plot = plot(window_avs[:,:midpoints], window_avs[:,:machine_queue_length], label = "Windowed Average Machining Queue Length", xlabel = "Time (hours)", ylabel = "Average Queue Length", title = "Scenario "*string(scenario-1)*": Machining Queue Length Over Time")
        assembly_plot = plot(window_avs[:,:midpoints], window_avs[:,:assembly_queue_length], label = "Windowed Average Assembly Queue Length", xlabel = "Time (hours)", ylabel = "Average Queue Length", title = "Scenario "*string(scenario-1)*": Assembly Queue Length Over Time")
        windowed_plot = plot(machining_plot, assembly_plot, layout = (2,1))
        display(windowed_plot)
        file_name = "Scenario_"*string(scenario-1)*"_Windowed_Averages.png"
        savefig(windowed_plot, file_name)
        teeprint(fp, stdout, "Displaying windowed average plots for scenario ",scenario-1,". Press Enter to continue...")
        readline()
    end
end

function main()

     #Initialise the terminal logger
    ti=now()
    dstring=Dates.format(ti,"yyyy-mm-dd HH MM SS")
    fname=string("TerminalLog Time",dstring,".txt")
    fp = open(fname, "w")
    teeprint(fp, stdout, "Started at ", dstring, "\n")

    #reading the parameters file
    factory_parameters = DataFrame(CSV.File("../parameters/scenarios.csv"; comment = "#"))

    max_T = 3000.0
    n_servers = 2
    time_units = "hours"

    seeds = 1:200
    harness(fp,factory_parameters, max_T, n_servers, time_units, seeds)
    ensembled_averages(fp,factory_parameters,seeds, max_T)
    windowed_averages(fp,factory_parameters, seeds, max_T)

    ti=now()
    dstring=Dates.format(ti,"yyyy-mm-dd HH MM SS")
    teeprint(fp, stdout, "Finished at ", dstring, "\n")
    # Close the terminal logger
    close(fp)
end

main()

